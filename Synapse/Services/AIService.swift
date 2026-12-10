import Foundation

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
    private let session: URLSession
    private let keyProvider: @Sendable () -> String?
    init(session: URLSession? = nil, keyProvider: @escaping @Sendable () -> String? = { Vault.read("ai-key") }) {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 120
        self.session = session ?? URLSession(configuration: c, delegate: APIRedirectGuard(), delegateQueue: nil)
        self.keyProvider = keyProvider
    }
    func complete(messages: [[String: String]], preferences p: Preferences, usedToday: Int, json: Bool = false) async throws -> AIReply {
        guard let key = keyProvider(), !key.isEmpty else { throw SynapseError.message("Добавь API-ключ в Профиль → ИИ") }
        guard !p.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw SynapseError.message("Укажи название модели в настройках ИИ") }
        guard usedToday < p.dailyTokenLimit else { throw SynapseError.message("Дневной лимит токенов достигнут") }
        guard let base = URL(string: p.apiBase), base.scheme == "https", base.host != nil, base.user == nil else { throw SynapseError.message("API-адрес должен быть HTTPS, например https://api.openai.com/v1") }
        var r = URLRequest(url: base.appendingPathComponent("chat/completions"))
        r.httpMethod = "POST"; r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["model": p.model, "messages": messages, "max_completion_tokens": min(4096, max(1, p.dailyTokenLimit - usedToday))]
        if json { body["response_format"] = ["type": "json_object"] }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, response) = try await session.data(for: r)
        guard let http = response as? HTTPURLResponse else { throw SynapseError.message("Нет ответа от API") }
        guard (200..<300).contains(http.statusCode) else {
            // Deliberately omit the response body: providers may echo submitted school data.
            throw SynapseError.message("API вернул \(http.statusCode). Проверь ключ, модель, баланс и поддержку Chat Completions.")
        }
        let obj = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        guard let choices = obj?["choices"] as? [[String: Any]], let first = choices.first,
              let message = first["message"] as? [String: Any], let text = message["content"] as? String, !text.isEmpty else { throw SynapseError.message("Модель вернула пустой ответ") }
        let usage = obj?["usage"] as? [String: Int] ?? [:]
        return AIReply(text: text, usage: UsageRecord(model: p.model, input: usage["prompt_tokens"] ?? 0, output: usage["completion_tokens"] ?? 0))
    }
}
struct SolutionPayload: Decodable {
    var solution: String
    var explanation: String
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
