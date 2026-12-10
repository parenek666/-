import SwiftUI
import BackgroundTasks

@main
@MainActor
struct SynapseApp: App {
    @StateObject private var store = AppStore.shared
    @Environment(\.scenePhase) private var phase
    init() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "app.synapse.personal.refresh", using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { task.setTaskCompleted(success: false); return }
            let work = Task { @MainActor in
                let store = AppStore.shared
                if Vault.read("sgo-at") != nil { await store.syncSchool() }
                SystemServices.scheduleRefresh(minutes: store.data.preferences.refreshMinutes)
                task.setTaskCompleted(success: !Task.isCancelled && store.notice == nil)
            }
            task.expirationHandler = { work.cancel() }
        }
    }
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
                .preferredColorScheme(store.data.preferences.theme == .mist ? .light : .dark)
                .onOpenURL { url in
                    guard url.scheme == "synapse" else { return }
                    if url.host == "capture" {
                        store.captureCameraImmediately = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains(where: { $0.name == "camera" && $0.value == "1" }) == true
                        store.showCapture = true
                    }
                    if url.host == "homework" { store.showPlan = true }
                }
                .task(id: phase) {
                    guard phase == .active else { return }
                    for id in WidgetBridge.consumeCompletions() { if let i = store.data.homework.firstIndex(where: { $0.id == id }) { store.data.homework[i].state = .done } }
                    store.save()
                    var lastPoll = Date()
                    while !Task.isCancelled {
                        if store.data.preferences.liveActivities {
                            try? await SystemServices.liveLesson(SchoolClock.current(store.effectiveLessons, at: Date()), next: SchoolClock.next(store.effectiveLessons, at: Date()))
                        }
                        do { try await Task.sleep(for: .seconds(30)) } catch { break }
                        guard phase == .active, !Task.isCancelled else { break }
                        if Date().timeIntervalSince(lastPoll) >= Double(store.data.preferences.refreshMinutes) * 60 {
                            if Vault.read("sgo-at") != nil { await store.syncSchool() }
                            lastPoll = Date()
                        }
                    }
                }
                .onChange(of: phase) { _, value in
                    if value == .active {
                        Task { if Vault.read("sgo-at") != nil { await store.syncSchool() }; store.startAutomation() }
                    } else if value == .background { store.save(); SystemServices.scheduleRefresh(minutes: store.data.preferences.refreshMinutes) }
                }
        }
    }
}
