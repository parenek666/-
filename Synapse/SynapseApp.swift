import SwiftUI
import BackgroundTasks
import AppIntents

struct QuickFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Начать пять минут фокуса"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        let store = AppStore.shared
        store.startFocus(store.pending.first, minutes: 5)
        return .result()
    }
}
struct ScheduleIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть расписание"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        AppStore.shared.tab = 4
        return .result()
    }
}
struct SynapseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: QuickFocusIntent(), phrases: ["Начать фокус в \(.applicationName)"], shortTitle: "Фокус", systemImageName: "timer")
        AppShortcut(intent: ScheduleIntent(), phrases: ["Открой расписание в \(.applicationName)"], shortTitle: "Расписание", systemImageName: "calendar")
    }
}

private struct FocusUpdate: Equatable {
    let session: FocusSession?
    let enabled: Bool
    let active: Bool
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.enabled == rhs.enabled && lhs.active == rhs.active && lhs.session?.deadline == rhs.session?.deadline &&
            lhs.session?.remaining == rhs.session?.remaining && lhs.session?.rest == rhs.session?.rest
    }
}
@main
@MainActor
struct SynapseApp: App {
    @StateObject private var store = AppStore.shared
    @State private var addFromWidget = false
    @State private var widgetSubject = ""
    @Environment(\.scenePhase) private var phase
    init() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "app.synapse.personal.refresh", using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            let work = Task { @MainActor in
                let store = AppStore.shared
                let connected = Vault.read("sgo-at") != nil
                let previous = store.data.school.lastSync
                if connected { await store.syncSchool(automatic: true) }
                if connected && store.data.school.requiresSignIn != true {
                    SystemServices.scheduleRefresh(minutes: 15)
                }
                let fresh = Date().timeIntervalSince(store.data.school.lastSync ?? .distantPast) < 90
                task.setTaskCompleted(success: !Task.isCancelled && store.data.school.requiresSignIn != true && (!connected || fresh || previous != store.data.school.lastSync))
            }
            task.expirationHandler = { work.cancel() }
        }
    }
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
                .background(WindowProbe().allowsHitTesting(false))
                .sheet(isPresented: $addFromWidget) {
                    NavigationStack {
                        HomeworkEditor(initialSubject: widgetSubject, quickEntry: true)
                    }
                    .environmentObject(store)
                    .environment(\.locale, Locale(identifier: "ru_RU"))
                    .environment(\.timeZone, TimeZone(identifier: store.data.preferences.timeZoneID) ?? .current)
                }
                .preferredColorScheme(store.data.preferences.skin.light ? .light : .dark)
                .onOpenURL { url in
                    guard url.scheme == "synapse" else { return }
                    if url.host == "add" {
                        let lessons = SchoolClock.preferred(store.data.lessons, zone: store.data.preferences.timeZoneID)
                        widgetSubject = SchoolClock.current(lessons, at: Date())?.subject ?? ""
                        addFromWidget = true
                        return
                    }
                    if url.host == "capture" {
                        store.captureCameraImmediately = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains(where: { $0.name == "camera" && $0.value == "1" }) == true
                        store.showCapture = true
                    }
                    if url.host == "homework" { store.tab = 1 }
                    if url.host == "schedule" { store.tab = 4 }
                    if url.host == "focus" { store.showFocus = true }
                }
                .task(id: FocusUpdate(session: store.data.focus, enabled: store.data.preferences.liveActivities, active: phase == .active)) {
                    guard phase == .active else { return }
                    do { try await SystemServices.liveFocus(store.data.preferences.liveActivities ? store.data.focus : nil) }
                    catch { store.notice = "Таймер работает в приложении. " + error.localizedDescription }
                }
                .task(id: phase) {
                    guard phase == .active else { return }
                    for id in WidgetBridge.consumeCompletions() { if let i = store.data.homework.firstIndex(where: { $0.id == id }) { store.data.homework[i].state = .done } }
                    store.save()
                    store.startAutomation()
                    if Vault.read("sgo-at") != nil && Date().timeIntervalSince(store.data.school.lastSync ?? .distantPast) >= 300 {
                        await store.syncSchool(automatic: true)
                    }
                    var lastPoll = Date()
                    while !Task.isCancelled {
                        store.resumeIfDue()
                        await store.retrySchoolIfNeeded()
                        if store.data.preferences.liveActivities {
                            try? await SystemServices.liveLesson(SchoolClock.current(store.effectiveLessons, at: Date()), next: SchoolClock.next(store.effectiveLessons, at: Date()))
                        }
                        do { try await Task.sleep(for: .seconds(30)) } catch { break }
                        guard phase == .active, !Task.isCancelled else { break }
                        if Date().timeIntervalSince(lastPoll) >= Double(store.data.preferences.refreshMinutes) * 60 {
                            if Vault.read("sgo-at") != nil { await store.syncSchool(automatic: true) }
                            lastPoll = Date()
                        }
                    }
                }
                .onChange(of: phase) { _, value in
                    if value == .active {
                        DeviceGate.shared.activate()
                        store.startAutomation()
                    } else if value == .background { DeviceGate.shared.background(); store.save()
                        if Vault.read("sgo-at") != nil && store.data.school.requiresSignIn != true {
                            SystemServices.scheduleRefresh(minutes: 15)
                        }
                    }
                }
        }
    }
}
