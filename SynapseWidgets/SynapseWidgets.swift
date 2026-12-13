import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit
import Foundation

struct FinishHomeworkIntent: AppIntent {
    static var title: LocalizedStringResource = "Отметить ДЗ выполненным"
    @Parameter(title: "Задание") var homeworkID: String
    init() {}
    init(id: String) { homeworkID = id }
    func perform() async throws -> some IntentResult {
        guard !homeworkID.isEmpty, let root = SharedGroup.root else { return .result() }
        let dir = root.appendingPathComponent("completions", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(homeworkID.utf8).write(to: dir.appendingPathComponent(UUID().uuidString), options: .atomic)
        let u = root.appendingPathComponent("widget.json")
        if let bytes = try? Data(contentsOf: u), var snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: bytes),
           snapshot.homeworkID == homeworkID {
            if let item = snapshot.queue?.first(where: { $0.id == homeworkID }) {
                snapshot.minutes = max(0, (snapshot.minutes ?? 0) - item.minutes)
                if item.minutes == 0 { snapshot.unestimated = max(0, (snapshot.unestimated ?? 0) - 1) }
                if item.ready { snapshot.ready = max(0, snapshot.ready - 1) }
            }
            snapshot.queue?.removeAll { $0.id == homeworkID }
            snapshot.pending = max(0, snapshot.pending - 1)
            snapshot.homeworkID = snapshot.queue?.first?.id
            snapshot.homeworkTitle = snapshot.queue?.first.map { $0.subject + " · " + $0.title }
            try JSONEncoder().encode(snapshot).write(to: u, options: .atomic)
        }
        WidgetCenter.shared.reloadAllTimelines(); return .result()
    }
}

struct Entry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
    var calendar: Calendar { SchoolClock.calendar(snapshot?.zone ?? TimeZone.current.identifier) }
    var lessons: [Lesson] { snapshot?.lessons ?? [] }
    var current: Lesson? { SchoolClock.current(lessons, at: date) }
    var next: Lesson? { SchoolClock.next(lessons, at: date) }
    var active: Lesson? { current ?? next }
    var day: [Lesson] {
        let target = active?.start ?? date
        return lessons.filter { calendar.isDate($0.start, inSameDayAs: target) }
    }
    var heading: String {
        guard let start = active?.start else { return "Сегодня" }
        if calendar.isDate(start, inSameDayAs: date) { return "Сегодня" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date),
           calendar.isDate(start, inSameDayAs: tomorrow) { return "Завтра" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU"); f.timeZone = calendar.timeZone
        f.dateFormat = "d MMM"
        return f.string(from: start)
    }
    func time(_ d: Date) -> String {
        String(format: "%02d:%02d", calendar.component(.hour, from: d), calendar.component(.minute, from: d))
    }
    var tasks: [WidgetTask] { snapshot?.queue ?? [] }
    var count: Int { snapshot?.pending ?? 0 }
    var minutes: Int { snapshot?.minutes ?? 0 }
    var durationText: String {
        if (snapshot?.unestimated ?? 0) > 0 { return minutes == 0 ? "Без оценки" : "от \(minutes) мин" }
        return "\(minutes) мин"
    }
    var until: Date? { current?.end ?? next?.start }
    var immediate: Bool { (until?.timeIntervalSince(date) ?? 99999) <= 3600 }
    static func sample() -> Entry {
        let now = Date()
        let names = ["Алгебра","История","Английский","Химия","Геометрия","Литература"]
        let lessons = names.enumerated().map { i, name -> Lesson in
            let start = now.addingTimeInterval(Double(i-1)*3300 - 760)
            return Lesson(id: String(i), subject: name, start: start, end: start.addingTimeInterval(2700),
                          room: ["304","207","112","301","304","210"][i], teacher: "", origin: "")
        }
        var s = WidgetSnapshot(updated: now, subject: names[1], room: "207", start: lessons[1].start,
                               end: lessons[1].end, homeworkID: nil, homeworkTitle: "Алгебра · № 304–307", pending: 3, ready: 1)
        s.minutes = 55; s.lessons = lessons
        s.queue = [WidgetTask(id: "sample", subject: "Алгебра", title: "№ 304–307", due: now.addingTimeInterval(86400), minutes: 25, ready: false),
                   WidgetTask(id: "example", subject: "Химия", title: "Параграф 19", due: now.addingTimeInterval(86400), minutes: 15, ready: true)]
        return Entry(date: now, snapshot: s)
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .sample() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? .sample() : read())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let e = read()
        var moments = Set(e.lessons.flatMap { [$0.start.addingTimeInterval(-3600), $0.start, $0.end] })
        if let end = e.snapshot?.focus?.deadline { moments.insert(end) }
        if let nextDay = e.calendar.date(byAdding: .day, value: 1, to: e.calendar.startOfDay(for: e.date)) { moments.insert(nextDay) }
        let cut = e.date.addingTimeInterval(12*3600)
        let times = moments.filter { $0 > e.date && $0 < cut }.sorted()
        let entries = [e] + times.prefix(40).map { Entry(date: $0, snapshot: e.snapshot) }
        completion(Timeline(entries: entries, policy: .after(cut)))
    }
    private func read() -> Entry {
        let url = SharedGroup.root?.appendingPathComponent("widget.json")
        let bytes = url.flatMap { try? Data(contentsOf: $0) }
        let snapshot = bytes.flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
        return Entry(date: Date(), snapshot: snapshot)
    }
}

enum Kind: String {
    case school = "SynapseSchool", agenda = "SynapseAgenda", dashboard = "SynapseOverview"
    case tasks = "SynapseTasks", add = "SynapseAdd", focus = "SynapseFocus"
    case load = "SynapseLoad", camera = "SynapseCamera", next = "SynapseNext"
    var title: String {
        switch self {
        case .school: return "До звонка"
        case .agenda: return "Расписание"
        case .dashboard: return "Мой день"
        case .tasks: return "Домашние задания"
        case .add: return "Добавить ДЗ"
        case .focus: return "Фокус"
        case .load: return "Нагрузка"
        case .camera: return "Снять задание"
        case .next: return "Следующий кабинет"
        }
    }
    var detail: String {
        switch self {
        case .school: return "Текущий урок и время до звонка."
        case .agenda: return "Ближайшие занятия, время и кабинеты."
        case .dashboard: return "Расписание, таймер, задания и быстрый ввод."
        case .tasks: return "Ближайшие задания с отметкой о выполнении."
        case .add: return "Открывает новое задание. Во время урока предмет уже заполнен."
        case .focus: return "Цель и оставшееся время."
        case .load: return "Сколько ДЗ осталось и сколько времени понадобится."
        case .camera: return "Открывает камеру для фото задания."
        case .next: return "Куда идти после звонка."
        }
    }
    var url: URL {
        switch self {
        case .camera: return URL(string: "synapse://capture?camera=1")!
        case .add: return URL(string: "synapse://add")!
        case .focus: return URL(string: "synapse://focus")!
        case .tasks,.load: return URL(string: "synapse://homework")!
        default: return URL(string: "synapse://schedule")!
        }
    }
    var families: [WidgetFamily] {
        switch self {
        case .dashboard: return [.systemLarge]
        case .agenda: return [.systemMedium, .systemLarge]
        case .tasks: return [.systemSmall, .systemMedium, .systemLarge]
        case .camera: return [.accessoryCircular, .accessoryRectangular, .systemSmall]
        case .add: return [.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium]
        case .school,.focus,.next,.load: return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        }
    }
    var color: Color {
        switch self {
        case .dashboard, .school: return Color(red: 0.39, green: 0.89, blue: 1)
        case .load, .tasks: return Color(red: 0.75, green: 1, blue: 0.37)
        case .next, .agenda: return Color(red: 1, green: 0.68, blue: 0.37)
        case .focus: return Color(red: 1, green: 0.5, blue: 0.69)
        case .add, .camera: return Color(red: 0.74, green: 0.68, blue: 1)
        }
    }
}

protocol PanelWidget: Widget { var kind: Kind { get } }
extension PanelWidget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind.rawValue, provider: Provider()) { entry in
            Panel(kind: kind, e: entry)
        }.configurationDisplayName(Text(kind.title)).description(Text(kind.detail)).supportedFamilies(kind.families)
    }
}

struct AgendaPanel: PanelWidget { let kind = Kind.agenda }
struct LoadPanel: PanelWidget { let kind = Kind.load }
struct NextPanel: PanelWidget { let kind = Kind.next }
struct CameraPanel: PanelWidget { let kind = Kind.camera }
struct FocusPanel: PanelWidget { let kind = Kind.focus }
struct DashboardPanel: PanelWidget { let kind = Kind.dashboard }
struct AddPanel: PanelWidget { let kind = Kind.add }
struct SchoolPanel: PanelWidget { let kind = Kind.school }
struct TasksPanel: PanelWidget { let kind = Kind.tasks }
struct MorePanels: WidgetBundle {
    var body: some Widget {
        AgendaPanel()
        LoadPanel()
        NextPanel()
        CameraPanel()
        FocusPanel()
    }
}
@main struct SynapseWidgetBundle: WidgetBundle {
    var body: some Widget {
        DashboardPanel()
        AddPanel()
        SchoolPanel()
        TasksPanel()
        MorePanels().body
        LiveLessonWidget()
        LiveFocusWidget()
    }
}

