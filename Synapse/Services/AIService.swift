import Foundation

struct ProviderPause: LocalizedError {
    let code: Int
    var errorDescription: String? {
        switch code {
        case 401,403: return "API \(code). Проверьте адрес провайдера и ключ. Для TokenPlan нужен https://tokenplan.su/v1."
        case 408, 500...599: return "Провайдер временно недоступен (HTTP \(code))."
        case 402: return "API 402. Проверьте баланс у провайдера."
        case 429: return "API 429. Превышен лимит запросов. Продолжите позже."
        default: return "API \(code). Проверьте адрес и ID модели."
        }
    }
}
struct AIReply {
    var text: String
    var usage: UsageRecord
}
final class APIRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme == "https" && request.url?.host == task.originalRequest?.url?.host ? request : nil)
    }
}
actor AIService {
    static let shared = AIService()
    private var running = false
    private var cached: (key: String, request: Data, endpoint: URL, result: String, model: String, time: Date)?
    private let session: URLSession
    private let keyProvider: @Sendable () -> String?
    init(session: URLSession? = nil, keyProvider: @escaping @Sendable () -> String? = { Vault.read("ai-key") }) {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 65; c.timeoutIntervalForResource = 110
        self.session = session ?? URLSession(configuration: c, delegate: APIRedirectGuard(), delegateQueue: nil)
        self.keyProvider = keyProvider
    }
    static func endpoint(_ raw: String) -> URL? {
        guard var parts = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else { return nil }
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        if path.isEmpty { path = "/v1" }
        parts.path = path.hasSuffix("/chat/completions") ? path : path + "/chat/completions"
        return parts.url
    }
    static func reason(_ error: Error) -> String {
        if let e = error as? URLError {
            switch e.code {
            case .notConnectedToInternet: return "Нет интернета. Проверьте подключение."
            case .networkConnectionLost: return "Связь с API оборвалась во время ответа."
            case .timedOut: return "Модель не успела ответить."
            case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost: return "Не удаётся подключиться к серверу. Проверьте сеть и адрес API."
            default: break
            }
        }
        if error is DecodingError { return "Модель вернула неполный или неверно оформленный ответ. Повторите запрос." }
        return error.localizedDescription
    }
    static func transient(_ error: Error) -> Bool {
        if let p = error as? ProviderPause { return p.code == 408 || p.code == 429 || (500...599).contains(p.code) }
        guard let e = error as? URLError else { return false }
        return [.networkConnectionLost,.timedOut,.notConnectedToInternet,.cannotConnectToHost,.cannotFindHost,.dnsLookupFailed].contains(e.code)
    }
    static func canSwitch(_ error: Error) -> Bool {
        if let e = error as? URLError { return [.networkConnectionLost,.timedOut].contains(e.code) }
        if let p = error as? ProviderPause { return [404,408,429].contains(p.code) || (500...599).contains(p.code) }
        return false
    }
    func complete(messages: [[String: String]], preferences p: Preferences, usedToday: Int, json: Bool = false, reuse: Bool = false, responseLimit: Int? = nil) async throws -> AIReply {
        guard let key = keyProvider(), !key.isEmpty else { throw SynapseError.message("Добавь API-ключ в Профиль → ИИ") }
        guard !p.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SynapseError.message("Укажи название модели в настройках ИИ") }
        guard usedToday < p.dailyTokenLimit else { throw SynapseError.message("Дневной лимит токенов достигнут") }
        guard let base = Self.endpoint(p.apiBase) else { throw SynapseError.message("API-адрес должен быть HTTPS, например https://api.openai.com/v1") }
        var r = URLRequest(url: base)
        r.httpMethod = "POST"; r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let ceiling = responseLimit ?? (p.shortAnswers == false ? 4096 : json ? 1500 : 800)
        let requestID = try JSONSerialization.data(withJSONObject: [p.model, messages, ceiling] as [Any], options: [.sortedKeys])
        if reuse, json, let hit = cached, hit.key == key, hit.endpoint == base, hit.request == requestID, Date().timeIntervalSince(hit.time) < 600 {
            return AIReply(text: hit.result, usage: UsageRecord(model: hit.model, input: 0, output: 0))
        }
        guard !running else { throw SynapseError.message("Запрос уже выполняется") }
        let inputEstimate = Self.estimate(messages)
        let available = p.dailyTokenLimit - usedToday - inputEstimate
        guard available >= 64 else { throw SynapseError.message("Мало токенов до дневного лимита. Сократите запрос.") }
        running = true; defer { running = false }
        let primary = p.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let spare = p.backupID
        var model = primary
        var plain = false
        var result: (String, [String: Any])?
        while result == nil {
            try Task.checkCancellation()
            var body: [String: Any] = ["model": model, "messages": messages]
            body[plain ? "max_tokens" : "max_completion_tokens"] = min(ceiling, available)
            if json && !plain { body["response_format"] = ["type": "json_object"] }
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            do {
                let (bytes, response) = try await session.data(for: r)
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                if [400,422].contains(http.statusCode), !plain {
                    let reason = String(decoding: bytes.prefix(4096), as: UTF8.self).lowercased()
                    if reason.contains("response_format") || reason.contains("max_completion_tokens") {
                        plain = true
                        continue
                    }
                }
                guard (200..<300).contains(http.statusCode) else {
                    if [401,402,403,404,408,429].contains(http.statusCode) || http.statusCode >= 500 {
                        throw ProviderPause(code: http.statusCode)
                    }
                    throw SynapseError.message("API \(http.statusCode). Проверьте формат запроса и поддержку Chat Completions.")
                }
                guard let obj = try? JSONSerialization.jsonObject(with: bytes) as? [String:Any],
                      let first = (obj["choices"] as? [[String:Any]])?.first,
                      let message = first["message"] as? [String:Any],
                      let text = message["content"] as? String, !text.isEmpty else {
                    throw SynapseError.message("Нет текста в ответе модели. Проверьте поддержку Chat Completions.")
                }
                result = (text,obj)
            } catch {
                guard !Task.isCancelled, Self.canSwitch(error), model == primary, !spare.isEmpty,
                      spare.lowercased() != primary.lowercased() else { throw error }
                model = spare
                plain = false
                try await Task.sleep(for: .milliseconds(450))
            }
        }
        guard let (text,obj) = result else { throw URLError(.badServerResponse) }
        let usage = obj?["usage"] as? [String: Any]
        let input = (usage?["prompt_tokens"] as? Int) ?? inputEstimate
        let output = (usage?["completion_tokens"] as? Int) ?? max(1, text.utf8.count / 3)
        if reuse && json && (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil {
            cached = (key, requestID, base, text, model, Date())
        }
        return AIReply(text: text, usage: UsageRecord(model: model, input: input, output: output))
    }
    static func estimate(_ messages: [[String: String]]) -> Int {
        6 + messages.reduce(0) { $0 + 5 + (($1["content"]?.utf8.count ?? 0) + 2) / 3 }
    }
}
struct SolutionPayload: Decodable {
    var solution: String
    var explanation: String
    var extraWorkMinutes: Int?
    var needsClarification: Bool
    var question: String?
    enum CodingKeys: String, CodingKey { case solution, explanation, extraWorkMinutes, needsClarification, question }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        question = try c.decodeIfPresent(String.self, forKey: .question)
        solution = try c.decodeIfPresent(String.self, forKey: .solution) ?? ""
        explanation = try c.decodeIfPresent(String.self, forKey: .explanation) ?? ""
        extraWorkMinutes = try c.decodeIfPresent(Int.self, forKey: .extraWorkMinutes)
        needsClarification = try c.decodeIfPresent(Bool.self, forKey: .needsClarification) ?? (solution.isEmpty && question != nil)
    }
}
struct SchedulePayload: Decodable {
    struct Row: Decodable { var subject: String; var date: String; var start: String; var end: String; var room: String?; var teacher: String? }
    var lessons: [Row]
    var questions: [String]?
}
struct MaterialSuggestion: Decodable {
    var title: String
    var subject: String
    var isHomework: Bool
    var dueDate: String?
    var confidence: Double
    var question: String?
    enum CodingKeys: String, CodingKey { case solution, explanation, extraWorkMinutes, needsClarification, question }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        question = try c.decodeIfPresent(String.self, forKey: .question)
        solution = try c.decodeIfPresent(String.self, forKey: .solution) ?? ""
        explanation = try c.decodeIfPresent(String.self, forKey: .explanation) ?? ""
        extraWorkMinutes = try c.decodeIfPresent(Int.self, forKey: .extraWorkMinutes)
        needsClarification = try c.decodeIfPresent(Bool.self, forKey: .needsClarification) ?? (solution.isEmpty && question != nil)
    }
}
