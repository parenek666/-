import WidgetKit
import SwiftUI
import AppIntents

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
        if let bytes = try? Data(contentsOf: u), var snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: bytes) {
            snapshot.homeworkID = nil; snapshot.homeworkTitle = "Выполнено · открой SYNAPSE для обновления"; snapshot.pending = max(0, snapshot.pending - 1)
            try JSONEncoder().encode(snapshot).write(to: u, options: .atomic)
        }
        WidgetCenter.shared.reloadAllTimelines(); return .result()
    }
}
struct Entry: TimelineEntry { var date: Date; var snapshot: WidgetSnapshot? }
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let e = read()
        var entries = [e]
        let boundaries = (e.snapshot?.lessons ?? []).flatMap { [$0.start, $0.end] }.filter { $0 > Date() }.sorted()
        for date in boundaries.prefix(32) {
            guard var s = e.snapshot else { continue }
            let l = SchoolClock.current(s.lessons, at: date) ?? SchoolClock.next(s.lessons, at: date)
            s.subject = l?.subject; s.start = l?.start; s.end = l?.end; s.room = l?.room
            entries.append(Entry(date: date, snapshot: s))
        }
        completion(Timeline(entries: entries, policy: .after(Date().addingTimeInterval(1800))))
    }
    func read() -> Entry {
        guard let url = SharedGroup.root?.appendingPathComponent("widget.json"), let bytes = try? Data(contentsOf: url), var s = try? JSONDecoder().decode(WidgetSnapshot.self, from: bytes) else { return Entry(date: Date(), snapshot: nil) }
        let l = SchoolClock.current(s.lessons, at: Date()) ?? SchoolClock.next(s.lessons, at: Date())
        s.subject = l?.subject; s.start = l?.start; s.end = l?.end; s.room = l?.room
        return Entry(date: Date(), snapshot: s)
    }
}
struct SynapseWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry
    var body: some View {
        Group {
            if family == .accessoryCircular { Link(destination: URL(string: "synapse://capture?camera=1")!) { Image(systemName: "camera.fill").font(.title2) } }
            else if family == .accessoryInline { Text(entry.snapshot?.subject ?? "SYNAPSE · добавить фото") }
            else if family == .accessoryRectangular {
                VStack(alignment: .leading) { Text(entry.snapshot?.subject ?? "SYNAPSE").bold(); if let end = entry.snapshot?.end, end > Date() { Text(end, style: .timer) } else { Link("Добавить фото", destination: URL(string: "synapse://capture?camera=1")!) } }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("SYNAPSE").font(.caption.bold()); Spacer(); Link(destination: URL(string: "synapse://capture?camera=1")!) { Image(systemName: "camera.fill") } }
                    if let s = entry.snapshot {
                        if let subject = s.subject, let start = s.start, let end = s.end, Date() < end {
                            Text(subject).font(.headline); Text(Date() < start ? start : end, style: .timer).font(.title2.bold())
                        } else { Text("\(s.pending) заданий").font(.title2.bold()); Text("\(s.ready) решений готово").font(.caption) }
                        if family != .systemSmall, let id = s.homeworkID { HStack { Text(s.homeworkTitle ?? "ДЗ").lineLimit(1); Spacer(); Button(intent: FinishHomeworkIntent(id: id)) { Image(systemName: "checkmark.circle") } } }
                    } else { Text("Открой SYNAPSE").font(.headline); Text("Настрой расписание и виджеты").font(.caption) }
                }
            }
        }.containerBackground(for: .widget) { LinearGradient(colors: [Color(red: 0.12, green: 0.06, blue: 0.24), .black], startPoint: .topLeading, endPoint: .bottomTrailing) }.widgetURL(URL(string: "synapse://homework"))
    }
}
struct SchoolWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "SynapseSchool", provider: Provider()) { SynapseWidgetView(entry: $0) }.configurationDisplayName("SYNAPSE").description("Текущий урок, ДЗ и быстрое фото").supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]) }
}
struct LiveLessonWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveLesson.self) { context in
            HStack { VStack(alignment: .leading) { Text("SYNAPSE").font(.caption.bold()); Text(context.state.subject).font(.headline); Text("Каб. " + context.state.room).font(.caption) }; Spacer(); Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).font(.title.bold()).monospacedDigit() }.padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.state.subject).font(.headline) }
                DynamicIslandExpandedRegion(.trailing) { Text("Каб. " + context.state.room) }
                DynamicIslandExpandedRegion(.bottom) { HStack { Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).monospacedDigit(); Text("Далее: " + context.state.nextSubject).font(.caption) } }
            } compactLeading: { Image(systemName: "waveform") } compactTrailing: { Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true).monospacedDigit().frame(width: 50) } minimal: { Image(systemName: "waveform") }.widgetURL(URL(string: "synapse://homework"))
        }
    }
}
@main struct SynapseWidgetBundle: WidgetBundle { var body: some Widget { SchoolWidget(); LiveLessonWidget() } }
