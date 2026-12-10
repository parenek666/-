import SwiftUI
import EventKit
import UserNotifications
import ActivityKit
import BackgroundTasks

@MainActor
enum SystemServices {
    static let eventStore = EKEventStore()
    static func notifications() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }
    static func scheduleBriefs(_ data: AppData) async throws {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["morning", "after-school"])
        if data.preferences.morningBrief {
            let content = UNMutableNotificationContent(); content.title = "Доброе утро. Это SYNAPSE."
            content.body = "Открой расписание и план на сегодня."; content.sound = .default
            var d = DateComponents(); d.hour = 7; d.minute = 30; d.timeZone = TimeZone(identifier: data.preferences.timeZoneID)
            try await center.add(UNNotificationRequest(identifier: "morning", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: true)))
        }
        let content = UNMutableNotificationContent(); content.title = "Школа закончилась"
        // Never put a stale snapshot of homework counts in a repeating notification.
        content.body = "Проверь новые задания и готовые решения в SYNAPSE."; content.sound = .default
        var d = DateComponents(); d.hour = data.preferences.afterSchoolHour; d.minute = 0; d.timeZone = TimeZone(identifier: data.preferences.timeZoneID)
        try await center.add(UNNotificationRequest(identifier: "after-school", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: true)))
    }
    static func calendars() async throws -> [EKCalendar] {
        guard try await eventStore.requestFullAccessToEvents() else { throw SynapseError.message("Разреши доступ к календарям в настройках iPhone") }
        return eventStore.calendars(for: .event).filter(\.allowsContentModifications)
    }
    static func exportPlan(_ plan: [PlanItem], calendarID: String) async throws -> Int {
        let cals = try await calendars()
        guard let cal = cals.first(where: { $0.calendarIdentifier == calendarID }) else { throw SynapseError.message("Выбери календарь. Для Google он должен быть добавлен в настройках iPhone.") }
        for item in plan {
            let marker = "synapse://plan/" + item.id
            let predicate = eventStore.predicateForEvents(withStart: item.start.addingTimeInterval(-86400), end: item.end.addingTimeInterval(86400), calendars: [cal])
            let existing = eventStore.events(matching: predicate).first { $0.url?.absoluteString == marker }
            let event = existing ?? EKEvent(eventStore: eventStore)
            event.calendar = cal; event.title = "SYNAPSE · " + item.title; event.startDate = item.start; event.endDate = item.end
            event.url = URL(string: marker); event.notes = "План проверки ДЗ. Повторный экспорт обновляет это событие."
            try eventStore.save(event, span: .thisEvent, commit: false)
        }
        try eventStore.commit(); return plan.count
    }
    static func liveLesson(_ lesson: Lesson?, next: Lesson?) async throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw SynapseError.message("Live Activities отключены в настройках iPhone") }
        guard let lesson else { for activity in Activity<LiveLesson>.activities { await activity.end(nil, dismissalPolicy: .immediate) }; return }
        let state = LiveLesson.ContentState(subject: lesson.subject, room: lesson.room, start: lesson.start, end: lesson.end, nextSubject: next?.subject ?? "Уроки закончились")
        if let existing = Activity<LiveLesson>.activities.first, existing.content.state.start == lesson.start {
            await existing.update(ActivityContent(state: state, staleDate: lesson.end)); return
        }
        for activity in Activity<LiveLesson>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        _ = try Activity.request(attributes: LiveLesson(title: "SYNAPSE"), content: ActivityContent(state: state, staleDate: lesson.end), pushType: nil)
    }
    static func scheduleRefresh(minutes: Int) {
        let r = BGAppRefreshTaskRequest(identifier: "app.synapse.personal.refresh")
        r.earliestBeginDate = Date(timeIntervalSinceNow: Double(max(15, minutes)) * 60)
        try? BGTaskScheduler.shared.submit(r)
    }
}
