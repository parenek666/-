import Foundation

enum BackgroundForm: String, Codable, CaseIterable, Identifiable {
    case orb = "Сфера", lens = "Линза", ribbon = "Лента", none = "Без формы"
    var id: String { rawValue }
}
enum ThemePreset: String, Codable, CaseIterable, Identifiable {
    case prism = "Prism"
    case obsidian = "Obsidian", porcelain = "Porcelain", chromatic = "Chromatic", mono = "Mono", custom = "Custom"
    case spectrum = "Spectrum", aurora = "Aurora", ion = "Ion", halo = "Halo", noir = "NOIR", mist = "MIST"
    var id: String { rawValue }
    var primary: String {
        switch self {
        case .prism: return "D8B5FF"
        case .obsidian, .custom: return "D2FA78"
        case .porcelain: return "903817"
        case .chromatic: return "FFAA80"
        case .mono: return "F0F0EE"
        case .spectrum: return "7934F6"; case .aurora: return "19CDB5"; case .ion: return "254AFF"; case .halo: return "B38A64"; case .noir: return "A878FF"; case .mist: return "7951BE" }
    }
    var secondary: String {
        switch self {
        case .prism: return "9249FF"
        case .obsidian, .custom: return "4BD6AD"
        case .porcelain: return "DC844A"
        case .chromatic: return "F34164"
        case .mono: return "979794"
        case .spectrum: return "FE80B8"; case .aurora: return "35A9F2"; case .ion: return "5AE8FF"; case .halo: return "E6C6A0"; case .noir: return "CCA9FF"; case .mist: return "B398DF" }
    }
    var light: Bool { self == .porcelain || self == .mist }
    var minimal: Bool { self == .noir || self == .mist || self == .mono }
}
enum CaptureLayout: String, Codable, CaseIterable, Identifiable {
    case capsule = "Капсула", split = "Фото / Файл", composer = "Строка добавления"
    var id: String { rawValue }
}
struct Preferences: Codable {
    var name = ""
    var theme: ThemePreset = .prism
    var form: BackgroundForm = .ribbon
    var primaryHex = ThemePreset.prism.primary
    var secondaryHex = ThemePreset.prism.secondary
    var atmosphere = 0.65
    var textGlow = 0.22
    var layout: CaptureLayout = .capsule
    var boldText = true
    var motion = true
    var onboarded = false
    var apiBase = "https://api.openai.com/v1"
    var model = ""
    var fallbackModel: String?
    var backupID: String {
        if let configured = fallbackModel { return configured.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard URL(string: apiBase.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() == "tokenplan.su" else { return "" }
        return model.lowercased().hasPrefix("gpt") ? "claude-sonnet-5-5" : "gpt-6-astra"
    }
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
    var sendSchoolContext = false
    // Optional additions keep previous JSON backups decodable.
    var economy: Bool?
    var compact: Bool?
    var haptics: Int?
    var dialDigits: Bool?
    var briefMinute: Int?
    var briefTime: Int { min(1439, max(0, briefMinute ?? 450)) }
    var shortAnswers: Bool?
    var homeWorkFirst: Bool?
    var visibleTabs: [Int]?
    var diaryMode: Bool?
    var diary: Bool { diaryMode == true }
    var diaryStyle: Int?
    var inkIndex: Int { (0...4).contains(diaryStyle ?? -1) ? (diaryStyle ?? 0) : 0 }
    var skin: ThemePreset { diary ? ([0, 4].contains(inkIndex) ? .mist : .noir) : theme }
    var sceneIndex: Int?
    var wallIndex: Int?
    var liveActivities = false
    var timeZoneID = TimeZone.current.identifier
    mutating func apply(_ preset: ThemePreset) {
        theme = preset
        if preset == .custom { return }
        primaryHex = preset.primary; secondaryHex = preset.secondary
        form = preset.minimal ? .none : preset == .porcelain ? .lens : .ribbon
        atmosphere = preset.minimal ? 0 : preset == .chromatic ? 0.96 : 0.65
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
    var estimateMinutes = 0
    var state: WorkState = .pending
    var solution = ""
    var explanation = ""
    var error = ""
    var origin = "Вручную"
    var sourceIDs: [String] = []
    var lessonID: String? = nil
    var remoteID: Int? = nil
    var updatedAt = Date()
    var spentSeconds: Int?
    var difficulty: Int?
    var solvedBy: String?
    var retryDate: Date?
    var retryAttempts: Int?
    var manualMinutes: Bool?
    var extraWorkMinutes: Int?
    var estimateNote: String?
    var durationText: String {
        if estimateMinutes > 0 { return (manualMinutes == true ? "" : "≈ ") + "\(estimateMinutes) мин" }
        switch state {
        case .solving: return "Решаю…"
        case .clarification: return "Нужно условие"
        case .failed: return "Нет оценки"
        default: return "После решения"
        }
    }
    static func total(_ tasks: [Homework]) -> String {
        let n = tasks.reduce(0) { $0 + max(0, $1.estimateMinutes) }
        let unknown = tasks.filter { $0.estimateMinutes <= 0 }.count
        if n == 0 { return unknown == 0 ? "0 мин" : "Без оценки" }
        return (unknown == 0 ? "≈ " : "от ") + "\(n) мин"
    }
    var revisions: [Revision]?
    struct Revision: Codable, Equatable {
        var date: Date
        var subject, text: String
        var due: Date
    }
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
struct GradePoint: Codable, Identifiable {
    var id: String
    var subject: String
    var date: String
    var value: Int
}
struct TermResult: Codable, Identifiable {
    var subject: String
    var period: String
    var value: String
    var id: String { period + "|" + subject.lowercased() }
}
struct SGOConnection: Codable {
    var marks: [GradePoint]?
    var results: [TermResult]?
    var gradeSync: Date?
    var gradeOwner: Int?
    var gradeYear: Int?

    var studentID: Int?
    var yearID: Int?
    var studentName = ""
    var lastSync: Date?
    var requiresSignIn: Bool?
    var message = "Не подключён"
}
struct FocusSession: Codable, Equatable {
    var homeworkID: String?
    var goal: String
    var duration: Int
    var remaining: Int
    var deadline: Date?
    var rest = false
    func left(at now: Date) -> Int {
        guard let deadline else { return remaining }
        return max(0, min(remaining, Int(ceil(deadline.timeIntervalSince(now)))))
    }
    mutating func toggle(at now: Date) {
        if deadline != nil { remaining = left(at: now); deadline = nil }
        else if remaining > 0 { deadline = now.addingTimeInterval(Double(remaining)) }
    }
}
struct LessonChange: Codable, Identifiable {
    var id = UUID()
    var time = Date()
    var before: [Lesson]
    var after: [Lesson]
}
struct AppData: Codable {
    var focus: FocusSession?
    var reviewed: [String]?
    var lessonChanges: [LessonChange]?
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
    static func freeMinutes(from start: Date, until end: Date, busy: [DateInterval]) -> Int {
        var cursor = start
        var free: TimeInterval = 0
        for period in busy.sorted(by: { $0.start < $1.start }) where period.end > cursor && period.start < end {
            free += max(0, period.start.timeIntervalSince(cursor))
            cursor = max(cursor, period.end)
            if cursor >= end { break }
        }
        return Int((free + max(0, end.timeIntervalSince(cursor))) / 60)
    }
    static func plan(work: [Homework], blocks: [PersonalBlock], start: Date, until limit: Date? = nil) -> [PlanItem] {
        var cursor = start
        var plan: [PlanItem] = []
        let busy = blocks.sorted { $0.start < $1.start }
        for item in sorted(work, now: start).filter({ $0.state != .done && !$0.optional }) {
            guard item.estimateMinutes > 0 else { continue }
            let duration = Double(item.estimateMinutes) * 60
            var candidate = cursor
            while let conflict = busy.first(where: { candidate < $0.end && candidate.addingTimeInterval(duration) > $0.start }) {
                candidate = conflict.end.addingTimeInterval(5 * 60)
            }
            if let limit, candidate.addingTimeInterval(duration) > limit { continue }
            cursor = candidate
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
