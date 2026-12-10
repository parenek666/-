import Foundation

enum BackgroundForm: String, Codable, CaseIterable, Identifiable {
    case orb = "Сфера", lens = "Линза", ribbon = "Лента", none = "Без формы"
    var id: String { rawValue }
}
enum ThemePreset: String, Codable, CaseIterable, Identifiable {
    case spectrum = "Spectrum", aurora = "Aurora", ion = "Ion", halo = "Halo", noir = "NOIR", mist = "MIST"
    var id: String { rawValue }
    var primary: String {
        switch self { case .spectrum: return "7934F6"; case .aurora: return "19CDB5"; case .ion: return "254AFF"; case .halo: return "B38A64"; case .noir: return "A878FF"; case .mist: return "7951BE" }
    }
    var secondary: String {
        switch self { case .spectrum: return "FE80B8"; case .aurora: return "35A9F2"; case .ion: return "5AE8FF"; case .halo: return "E6C6A0"; case .noir: return "CCA9FF"; case .mist: return "B398DF" }
    }
    var minimal: Bool { self == .noir || self == .mist }
}
enum CaptureLayout: String, Codable, CaseIterable, Identifiable {
    case capsule = "Капсула", split = "Фото / Файл", composer = "Строка добавления"
    var id: String { rawValue }
}
struct Preferences: Codable {
    var name = ""
    var theme: ThemePreset = .spectrum
    var form: BackgroundForm = .orb
    var primaryHex = "7934F6"
    var secondaryHex = "FE80B8"
    var atmosphere = 0.65
    var textGlow = 0.75
    var layout: CaptureLayout = .capsule
    var boldText = true
    var motion = true
    var onboarded = false
    var apiBase = "https://api.openai.com/v1"
    var model = ""
    var dailyTokenLimit = 20000
    var autoSolve = false
    var refreshMinutes = 30
    var morningBrief = true
    var afterSchoolHour = 15
    var studyStartHour = 16
    var calendarID = ""
    var teacherInstructions: [String: String] = [:]
    var subjectLevels: [String: String] = [:]
    var cloudBackup = false
    var sendSchoolContext = true
    var liveActivities = false
    var timeZoneID = TimeZone.current.identifier
    mutating func apply(_ preset: ThemePreset) {
        theme = preset; primaryHex = preset.primary; secondaryHex = preset.secondary
        if preset.minimal { form = .none; atmosphere = 0.15 } else { form = .orb; atmosphere = 0.65 }
    }
}
struct Lesson: Codable, Identifiable, Equatable {
    var id: String
    var subject: String
    var start: Date
    var end: Date
    var room: String
    var teacher: String
    var origin: String
}
enum WorkState: String, Codable { case pending, solving, ready, clarification, failed, done }
struct Homework: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var subject: String
    var text: String
    var due: Date
    var optional = false
    var additional = false
    var estimateMinutes = 20
    var state: WorkState = .pending
    var solution = ""
    var explanation = ""
    var error = ""
    var origin = "Вручную"
    var sourceIDs: [String] = []
    var lessonID: String? = nil
    var remoteID: Int? = nil
    var updatedAt = Date()
}
enum SourceKind: String, Codable, CaseIterable { case photo = "Фото", textbook = "Учебник", document = "Документ", link = "Ссылка" }
struct Material: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var title: String
    var subject: String
    var kind: SourceKind
    var filename: String?
    var url: String?
    var text: String
    var created = Date()
}
struct UsageRecord: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var model: String
    var input: Int
    var output: Int
}
struct ChatMessage: Codable, Identifiable {
    var id = UUID()
    var role: String
    var content: String
}
struct PersonalBlock: Codable, Identifiable {
    var id = UUID()
    var title: String
    var start: Date
    var end: Date
    var calendarEventID: String?
}
struct SchoolIdentity: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
}
struct SGOConnection: Codable {
    var studentID: Int?
    var yearID: Int?
    var studentName = ""
    var lastSync: Date?
    var message = "Не подключён"
}
struct AppData: Codable {
    var preferences = Preferences()
    var lessons: [Lesson] = []
    var homework: [Homework] = []
    var materials: [Material] = []
    var usage: [UsageRecord] = []
    var chat: [ChatMessage] = []
    var personal: [PersonalBlock] = []
    var school = SGOConnection()
}
struct PlanItem: Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var homeworkID: String?
}
enum SchoolClock {
    static func preferred(_ lessons: [Lesson], zone: String) -> [Lesson] {
        let cal = calendar(zone)
        let photoDays = Set(lessons.filter { $0.origin == "Фото · подтверждено" }.map { cal.startOfDay(for: $0.start) })
        return lessons.filter { $0.origin != "СГО 73" || !photoDays.contains(cal.startOfDay(for: $0.start)) }.sorted { $0.start < $1.start }
    }
    static func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone) ?? .current; return c
    }
    static func current(_ lessons: [Lesson], at date: Date) -> Lesson? {
        lessons.first { $0.start <= date && date < $0.end }
    }
    static func next(_ lessons: [Lesson], at date: Date) -> Lesson? {
        lessons.filter { $0.start > date }.min { $0.start < $1.start }
    }
    static func sorted(_ work: [Homework], now: Date) -> [Homework] {
        work.sorted {
            if ($0.state == .done) != ($1.state == .done) { return $0.state != .done }
            if $0.optional != $1.optional { return !$0.optional }
            if $0.due != $1.due { return $0.due < $1.due }
            return $0.id < $1.id
        }
    }
    static func plan(work: [Homework], blocks: [PersonalBlock], start: Date) -> [PlanItem] {
        var cursor = start
        var plan: [PlanItem] = []
        let busy = blocks.sorted { $0.start < $1.start }
        for item in sorted(work, now: start).filter({ $0.state != .done && !$0.optional }) {
            let duration = Double(max(5, item.estimateMinutes)) * 60
            while let conflict = busy.first(where: { cursor < $0.end && cursor.addingTimeInterval(duration) > $0.start }) {
                cursor = conflict.end.addingTimeInterval(5 * 60)
            }
            plan.append(PlanItem(id: item.id, title: item.subject, start: cursor, end: cursor.addingTimeInterval(duration), homeworkID: item.id))
            cursor = cursor.addingTimeInterval(duration + 5 * 60)
        }
        return plan
    }
}
enum SynapseError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(s) = self { return s }; return nil }
}
