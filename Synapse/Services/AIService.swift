import Foundation

struct ProviderPause: LocalizedError {
    let code: Int
    var errorDescription: String? {
        switch code {
        case 401,403: return "API \(code). Проверьте адрес провайдера и ключ. Для TokenPlan нужен https://tokenplan.su/v1."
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
    private var cached: (key: String, request: Data, endpoint: URL, result: String, time: Date)?
    private let session: URLSession
    private let keyProvider: @Sendable () -> String?
    init(session: URLSession? = nil, keyProvider: @escaping @Sendable () -> String? = { Vault.read("ai-key") }) {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 120
        self.session = session ?? URLSession(configuration: c, delegate: APIRedirectGuard(), delegateQueue: nil)
        self.keyProvider = keyProvider
    }
    func complete(messages: [[String: String]], preferences p: Preferences, usedToday: Int, json: Bool = false, reuse: Bool = false, responseLimit: Int? = nil) async throws -> AIReply {
        guard let key = keyProvider(), !key.isEmpty else { throw SynapseError.message("Добавь API-ключ в Профиль → ИИ") }
        guard !p.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SynapseError.message("Укажи название модели в настройках ИИ") }
        guard usedToday < p.dailyTokenLimit else { throw SynapseError.message("Дневной лимит токенов достигнут") }
        guard let base = URL(string: p.apiBase), base.scheme == "https", base.host != nil, base.user == nil else { throw SynapseError.message("API-адрес должен быть HTTPS, например https://api.openai.com/v1") }
        var r = URLRequest(url: base.appendingPathComponent("chat/completions"))
        r.httpMethod = "POST"; r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let ceiling = responseLimit ?? (p.shortAnswers == false ? 4096 : json ? 1500 : 800)
        let requestID = try JSONSerialization.data(withJSONObject: [p.model, messages, ceiling] as [Any], options: [.sortedKeys])
        if reuse, json, let hit = cached, hit.key == key, hit.endpoint == base, hit.request == requestID, Date().timeIntervalSince(hit.time) < 600 {
            return AIReply(text: hit.result, usage: UsageRecord(model: p.model, input: 0, output: 0))
        }
        guard !running else { throw SynapseError.message("Запрос уже выполняется") }
        let inputEstimate = Self.estimate(messages)
        let available = p.dailyTokenLimit - usedToday - inputEstimate
        guard available >= 64 else { throw SynapseError.message("Мало токенов до дневного лимита. Сократите запрос.") }
        running = true; defer { running = false }
        var body: [String: Any] = ["model": p.model, "messages": messages, "max_completion_tokens": min(ceiling, available)]
        if json { body["response_format"] = ["type": "json_object"] }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, response) = try await session.data(for: r)
        guard let http = response as? HTTPURLResponse else { throw SynapseError.message("Нет ответа от API") }
        guard (200..<300).contains(http.statusCode) else {
            if [401,402,403,404,429].contains(http.statusCode) { throw ProviderPause(code: http.statusCode) }
            // Deliberately omit the response body: providers may echo submitted school data.
            throw SynapseError.message("API вернул \(http.statusCode). Проверь ключ, модель, баланс и поддержку Chat Completions.")
        }
        let obj = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        guard let choices = obj?["choices"] as? [[String: Any]], let first = choices.first,
              let message = first["message"] as? [String: Any], let text = message["content"] as? String, !text.isEmpty else { throw SynapseError.message("Модель вернула пустой ответ") }
        let usage = obj?["usage"] as? [String: Any]
        let input = (usage?["prompt_tokens"] as? Int) ?? inputEstimate
        let output = (usage?["completion_tokens"] as? Int) ?? max(1, text.utf8.count / 3)
        if reuse && json && (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil {
            cached = (key, requestID, base, text, Date())
        }
        return AIReply(text: text, usage: UsageRecord(model: p.model, input: input, output: output))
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
}
