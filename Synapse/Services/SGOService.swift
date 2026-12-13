import Foundation
import WebKit

struct SchoolLoginRequired: LocalizedError {
    var errorDescription: String? { "СГО запросил подтверждение входа. Сохранённые уроки и ДЗ доступны." }
}
struct SGOImport {
    var students: [SchoolIdentity]
    var studentID: Int
    var yearID: Int
    var lessons: [Lesson]
    var homework: [Homework]
    var marks: [GradePoint] = []
    var gradesFrom: String?
}
struct SGOAttachment: Identifiable {
    var id: Int
    var name: String
}
final class SGORedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        // Never forward the school's 'at' header to an identity provider or another host.
        completionHandler(request.url?.host == "sgo.cit73.ru" && request.url?.scheme == "https" ? request : nil)
    }
}
@MainActor
final class SGOService {
    static let shared = SGOService()
    static let host = "sgo.cit73.ru"
    static let base = URL(string: "https://sgo.cit73.ru")!
    private var syncing = false

    func sync(studentID: Int?, zoneID: String, from: Date, to: Date, candidate: String? = nil, loadMarks: Bool = false) async throws -> SGOImport {
        guard !syncing else { throw SynapseError.message("Синхронизация СГО уже выполняется") }
        syncing = true; defer { syncing = false }
        guard let token = candidate ?? Vault.read("sgo-at"), !token.isEmpty else { throw SynapseError.message("Сначала войди в СГО 73 через Госуслуги") }
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 35
        for cookie in cookies where cookie.domain == Self.host || cookie.domain == "." + Self.host { c.httpCookieStorage?.setCookie(cookie) }
        let session = URLSession(configuration: c, delegate: SGORedirectGuard(), delegateQueue: nil); defer { session.invalidateAndCancel() }
        func get(_ path: String, _ query: [URLQueryItem] = []) async throws -> [String: Any] {
            var u = URLComponents(url: Self.base.appendingPathComponent("webapi/" + path), resolvingAgainstBaseURL: false)!
            u.queryItems = query.isEmpty ? nil : query
            var request = URLRequest(url: u.url!); request.setValue(token, forHTTPHeaderField: "at")
            request.setValue(Self.base.absoluteString + "/", forHTTPHeaderField: "Referer")
            let (d, res) = try await session.data(for: request)
            guard let http = res as? HTTPURLResponse else { throw SynapseError.message("СГО не ответил") }
            let landedOnLogin = http.mimeType == "text/html" &&
                (http.url?.path.lowercased().contains("login") == true || http.url?.path == "/")
            if http.statusCode == 401 || landedOnLogin { throw SchoolLoginRequired() }
            if http.statusCode == 403 { throw SynapseError.message("СГО ограничил доступ. Проверьте профиль ученика на портале.") }
            // Persist only the portal's own successful cookie rotations, with original expiry.
            if (200..<300).contains(http.statusCode), let url = http.url, url.host == Self.host,
               let fields = http.allHeaderFields as? [String:String] {
                for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
                where cookie.domain == Self.host || cookie.domain == "." + Self.host {
                    await WKWebsiteDataStore.default().httpCookieStore.setCookie(cookie)
                }
            }
            guard (200..<300).contains(http.statusCode), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { throw SynapseError.message("СГО изменил API или временно недоступен (\(http.statusCode)). Сохранённые данные доступны офлайн.") }
            return o
        }
        let info: [String:Any]
        do { info = try await get("student/diary/init") }
        catch is SchoolLoginRequired where candidate == nil {
            try await Task.sleep(for: .seconds(2))
            info = try await get("student/diary/init")
        }
        let students = (info["students"] as? [[String: Any]] ?? []).compactMap { s -> SchoolIdentity? in
            guard let id = (s["studentId"] as? NSNumber)?.intValue else { return nil }
            return SchoolIdentity(id: id, name: s["nickName"] as? String ?? s["name"] as? String ?? "Ученик \(id)")
        }
        guard !students.isEmpty else { throw SynapseError.message("СГО не вернул учеников. Открой раздел «Дневник» на сайте, затем повтори.") }
        let selected = students.first { $0.id == studentID } ?? students[0]
        let year = try await get("years/current")
        guard let yearID = (year["id"] as? NSNumber)?.intValue else { throw SynapseError.message("Не найден учебный год СГО") }
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(identifier: zoneID)
        let json = try await get("student/diary", [URLQueryItem(name: "studentId", value: String(selected.id)), URLQueryItem(name: "yearId", value: String(yearID)), URLQueryItem(name: "weekStart", value: formatter.string(from: from)), URLQueryItem(name: "weekEnd", value: formatter.string(from: to)), URLQueryItem(name: "withLaAssigns", value: "true")])
        let parsed = try SGONormalizer.parse(json, zoneID: zoneID)
        var result = SGOImport(students: students, studentID: selected.id, yearID: yearID, lessons: parsed.0, homework: parsed.1)
        result.marks = SGONormalizer.grades(json)
        if loadMarks {
            let start = SchoolClock.calendar(zoneID).date(byAdding: .day, value: -13, to: from)!
            let since = formatter.string(from: start)
            let query = ["studentId": String(selected.id), "yearId": String(yearID),
                         "weekStart": since, "weekEnd": formatter.string(from: from), "withLaAssigns": "true"]
            if let history = try? await get("student/diary", query.map { URLQueryItem(name:$0.key,value:$0.value) }),
               history["weekDays"] is [[String:Any]] {
                result.gradesFrom = since
                result.marks += SGONormalizer.grades(history)
            }
        }
        return result
    }
    private func attachmentRequest(path: String, method: String = "GET", body: [String: Any]? = nil, studentID: Int? = nil) async throws -> Data {
        guard let token = Vault.read("sgo-at") else { throw SynapseError.message("Нужен повторный вход в СГО") }
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 60
        for cookie in cookies where cookie.domain == Self.host || cookie.domain == "." + Self.host { c.httpCookieStorage?.setCookie(cookie) }
        let session = URLSession(configuration: c, delegate: SGORedirectGuard(), delegateQueue: nil); defer { session.invalidateAndCancel() }
        var u = URLComponents(url: Self.base.appendingPathComponent("webapi/" + path), resolvingAgainstBaseURL: false)!
        if let studentID { u.queryItems = [URLQueryItem(name: "studentId", value: String(studentID))] }
        var r = URLRequest(url: u.url!); r.httpMethod = method; r.setValue(token, forHTTPHeaderField: "at"); r.setValue(Self.base.absoluteString, forHTTPHeaderField: "Referer")
        if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (bytes, response) = try await session.data(for: r)
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw SchoolLoginRequired() }
        guard let h = response as? HTTPURLResponse, (200..<300).contains(h.statusCode) else { throw SynapseError.message("СГО не отдал вложение. Проверь сессию и доступ к файлу.") }
        if let url = h.url, url.host == Self.host, let fields = h.allHeaderFields as? [String:String], token == Vault.read("sgo-at") {
            for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
                where cookie.domain == Self.host || cookie.domain == "." + Self.host {
                await WKWebsiteDataStore.default().httpCookieStore.setCookie(cookie)
            }
        }
        guard bytes.count <= 100 * 1024 * 1024 else { throw SynapseError.message("Вложение больше 100 МБ") }
        return bytes
    }
    func checkDiary() async throws {
        guard !syncing else { return }
        _ = try await attachmentRequest(path: "student/diary/init")
    }
    func attachments(assignment: Int, studentID: Int) async throws -> [SGOAttachment] {
        let bytes = try await attachmentRequest(path: "student/diary/get-attachments", method: "POST", body: ["assignId": [assignment]], studentID: studentID)
        guard let list = try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]] else { throw SynapseError.message("Незнакомый формат вложений СГО") }
        return list.flatMap { $0["attachments"] as? [[String: Any]] ?? [] }.compactMap { a in
            guard let id = (a["id"] as? NSNumber)?.intValue else { return nil }
            return SGOAttachment(id: id, name: a["originalFileName"] as? String ?? a["name"] as? String ?? "Файл \(id)")
        }
    }
    func download(_ attachment: SGOAttachment) async throws -> URL {
        let bytes = try await attachmentRequest(path: "attachments/\(attachment.id)")
        let ext = URL(fileURLWithPath: attachment.name).pathExtension
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + (ext.isEmpty ? "" : "." + ext))
        try bytes.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication); return url
    }
}
enum SGONormalizer {
    static func parse(_ json: [String: Any], zoneID: String) throws -> ([Lesson], [Homework]) {
        guard let days = json["weekDays"] as? [[String: Any]] else { throw SynapseError.message("Незнакомый формат дневника СГО: weekDays отсутствует") }
        var lessons: [Lesson] = [], work: [Homework] = []
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: zoneID); f.dateFormat = "yyyy-MM-dd HH:mm"
        for day in days {
            guard let rawDate = day["date"] as? String else { continue }
            let date = String(rawDate.prefix(10))
            for item in day["lessons"] as? [[String: Any]] ?? [] {
                let subject = item["subjectName"] as? String ?? item["subject"] as? String ?? "Предмет"
                let lessonID = (item["lessonId"] as? NSNumber)?.stringValue ?? (item["id"] as? NSNumber)?.stringValue ?? "\(date)-\(item["number"] ?? "")-\(subject)"
                let rawStart = item["startTime"] as? String ?? ""
                let rawEnd = item["endTime"] as? String ?? ""
                let start = f.date(from: date + " " + String(rawStart.prefix(5)))
                let end = f.date(from: date + " " + String(rawEnd.prefix(5)))
                if let start, let end, end > start {
                    lessons.append(Lesson(id: "sgo-" + lessonID, subject: subject, start: start, end: end, room: item["room"] as? String ?? "", teacher: item["teacherName"] as? String ?? "", origin: "СГО 73"))
                }
                let fallbackDue = end ?? f.date(from: date + " 23:59")
                for a in item["assignments"] as? [[String: Any]] ?? [] {
                    guard let id = (a["id"] as? NSNumber)?.intValue ?? (a["assignmentId"] as? NSNumber)?.intValue else { continue }
                    let text = a["assignmentName"] as? String ?? a["name"] as? String ?? ""
                    guard !text.isEmpty else { continue }
                    let explicitDate = (a["dueDate"] as? String).map { String($0.prefix(10)) }
                    guard let due = explicitDate.flatMap({ f.date(from: $0 + " 23:59") }) ?? fallbackDue else { continue }
                    let type = a["typeId"] as? Int
                    // SGO uses type 3 for homework; unknown types stay visible rather than silently discarded.
                    if let type, type != 3 { continue }
                    var h = Homework(id: "sgo-assignment-\(id)", subject: subject, text: text, due: due)
                    h.origin = "СГО 73"; h.remoteID = id; h.lessonID = "sgo-" + lessonID
                    h.optional = (a["isMandatory"] as? Bool) == false
                    work.append(h)
                }
            }
        }
        return (lessons.sorted { $0.start < $1.start }, work)
    }
}

extension SGONormalizer {
    static func grades(_ json: [String:Any]) -> [GradePoint] {
        var list = [GradePoint]()
        for day in json["weekDays"] as? [[String:Any]] ?? [] {
            guard let stamp = day["date"] as? String else { continue }
            let date = String(stamp.prefix(10))
            for lesson in day["lessons"] as? [[String:Any]] ?? [] {
                guard let subject = (lesson["subjectName"] ?? lesson["subject"]) as? String else { continue }
                let assignments = lesson["assignments"] as? [[String:Any]] ?? []
                for (i,a) in assignments.enumerated() {
                    guard let raw = a["mark"] else { continue }
                    let mark = raw as? [String:Any]
                    guard let value = Int(String(describing: mark?["mark"] ?? mark?["value"] ?? raw)), (1...5).contains(value) else { continue }
                    let key = a["id"] ?? a["assignmentId"] ?? "\(lesson["lessonId"] ?? lesson["number"] ?? "")-\(i)"
                    list.append(GradePoint(id:"\(date)|\(subject)|\(key)",subject:subject,date:date,value:value))
                }
            }
        }
        return list
    }
}
