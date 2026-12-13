import Foundation
import WidgetKit

enum SharedGroup {
    static let id = "group.app.synapse.personal"
    static var root: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
}
struct WidgetTask: Codable, Identifiable {
    var id: String
    var subject: String
    var title: String
    var due: Date
    var minutes: Int
    var ready: Bool
}

struct WidgetSnapshot: Codable {
    var queue: [WidgetTask]?
    var unestimated: Int?
    var completedToday: Int?

    var updated: Date
    var subject: String?
    var room: String?
    var start: Date?
    var end: Date?
    var homeworkID: String?
    var homeworkTitle: String?
    var pending: Int
    var ready: Int
    var lessons: [Lesson] = []
    var focus: FocusSession?
    var minutes: Int?
    var zone: String?
}
enum WidgetBridge {
    static func write(_ data: AppData) {
        guard let root = SharedGroup.root else { return }
        let lessons = SchoolClock.preferred(data.lessons, zone: data.preferences.timeZoneID)
        let current = SchoolClock.current(lessons, at: Date()) ?? SchoolClock.next(lessons, at: Date())
        let pending = SchoolClock.sorted(data.homework.filter { $0.state != .done }, now: Date())
        var snapshot = WidgetSnapshot(updated: Date(), subject: current?.subject, room: current?.room, start: current?.start, end: current?.end, homeworkID: pending.first?.id, homeworkTitle: pending.first.map { $0.subject + ": " + $0.text }, pending: pending.count, ready: pending.filter { $0.state == .ready }.count)
        snapshot.focus = data.focus
        snapshot.unestimated = pending.filter { $0.estimateMinutes == 0 }.count
        snapshot.minutes = pending.reduce(0) { $0 + $1.estimateMinutes }
        snapshot.zone = data.preferences.timeZoneID
        let calendar = SchoolClock.calendar(data.preferences.timeZoneID)
        let midnight = calendar.startOfDay(for: snapshot.updated)
        snapshot.lessons = Array(lessons.lazy.filter { $0.start >= midnight && $0.end > $0.start }.prefix(64))
        snapshot.queue = pending.prefix(8).map { task in
            WidgetTask(id: task.id, subject: task.subject, title: String(task.text.prefix(125)),
                       due: task.due, minutes: task.estimateMinutes, ready: task.state == .ready)
        }
        snapshot.completedToday = data.homework.filter {
            $0.state == .done && calendar.isDate($0.updatedAt, inSameDayAs: snapshot.updated)
        }.count
        if let d = try? JSONEncoder().encode(snapshot) { try? d.write(to: root.appendingPathComponent("widget.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        WidgetCenter.shared.reloadAllTimelines()
    }
    static func consumeCompletions() -> [String] {
        guard let root = SharedGroup.root else { return [] }
        let dir = root.appendingPathComponent("completions", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { u in guard let s = try? String(contentsOf: u) else { return nil }; try? FileManager.default.removeItem(at: u); return s }
    }
}
