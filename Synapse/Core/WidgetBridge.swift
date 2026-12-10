import Foundation
import WidgetKit

enum SharedGroup {
    static let id = "group.app.synapse.personal"
    static var root: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
}
struct WidgetSnapshot: Codable {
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
}
enum WidgetBridge {
    static func write(_ data: AppData) {
        guard let root = SharedGroup.root else { return }
        let lessons = SchoolClock.preferred(data.lessons, zone: data.preferences.timeZoneID)
        let current = SchoolClock.current(lessons, at: Date()) ?? SchoolClock.next(lessons, at: Date())
        let pending = SchoolClock.sorted(data.homework.filter { $0.state != .done }, now: Date())
        var snapshot = WidgetSnapshot(updated: Date(), subject: current?.subject, room: current?.room, start: current?.start, end: current?.end, homeworkID: pending.first?.id, homeworkTitle: pending.first.map { $0.subject + ": " + $0.text }, pending: pending.count, ready: pending.filter { $0.state == .ready }.count)
        snapshot.lessons = lessons.filter { $0.end > Date() }.sorted { $0.start < $1.start }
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
