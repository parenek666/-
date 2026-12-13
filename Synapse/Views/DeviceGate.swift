import SwiftUI
import LocalAuthentication
import UIKit

// The privacy window stays above sheets, preserving the portal during an MFA round trip.
@MainActor
final class DeviceGate: ObservableObject {
    static let shared = DeviceGate()
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "synapse.deviceLock")
    @Published private(set) var locked = false
    @Published private(set) var checking = false
    @Published var message = ""
    private weak var appWindow: UIWindow?
    private var cover: UIWindow?
    private var context: LAContext?
    private var attempted = false

    func attach(_ window: UIWindow) {
        guard appWindow !== window else { return }
        appWindow = window
        guard enabled else { return }
        shield()
        if window.windowScene?.activationState == .foregroundActive { activate() }
    }

    private func shield() {
        guard enabled, let scene = appWindow?.windowScene else { return }
        locked = true
        guard cover == nil else { return }
        appWindow?.endEditing(true)
        appWindow?.accessibilityElementsHidden = true
        appWindow?.isUserInteractionEnabled = false
        let w = UIWindow(windowScene: scene)
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        w.backgroundColor = .black
        w.rootViewController = UIHostingController(rootView: UnlockPanel(gate: self))
        cover = w
        w.makeKeyAndVisible()
    }

    func background() {
        context?.invalidate()
        context = nil
        checking = false
        attempted = false
        message = ""
        shield()
    }

    func activate() {
        guard enabled && locked && !attempted && !checking else { return }
        attempted = true
        verify()
    }

    func verify(setting: Bool? = nil) {
        guard !checking else { return }
        let auth = LAContext()
        guard auth.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            message = "Включите код-пароль в настройках iPhone."
            return
        }
        context = auth
        checking = true
        message = ""
        Task { @MainActor in
            let reason = setting == nil ? "Открыть SYNAPSE" : "Изменить защиту SYNAPSE"
            let ok = (try? await auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
            guard context === auth else { return }
            context = nil
            checking = false
            guard ok else { message = "Подтверждение отменено. Можно повторить."; return }
            if let setting {
                enabled = setting
                UserDefaults.standard.set(setting, forKey: "synapse.deviceLock")
            }
            if locked {
                cover?.isHidden = true
                cover = nil
                appWindow?.isUserInteractionEnabled = true
                appWindow?.accessibilityElementsHidden = false
                appWindow?.makeKey()
                locked = false
            }
        }
    }
}

struct WindowProbe: UIViewRepresentable {
    final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { DeviceGate.shared.attach(window) }
        }
    }
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ uiView: Probe, context: Context) {}
}

private struct UnlockPanel: View {
    @ObservedObject var gate: DeviceGate
    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: "183664"), .black], center: .top, startRadius: 4, endRadius: 600).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.cyan)
                Text("SYNAPSE").font(.title2.bold()).tracking(4)
                Button("Разблокировать", systemImage: "faceid") { gate.verify() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(gate.checking)
                Text(gate.message).font(.footnote).multilineTextAlignment(.center)
            }.foregroundStyle(.white).padding()
        }.preferredColorScheme(.dark)
    }
}

struct PrivacySettings: View {
    @ObservedObject var gate = DeviceGate.shared
    @AppStorage("synapse.autoStudent") var autoStudent = false
    var body: some View {
        Section("Быстрый вход") {
            Toggle("Восстанавливать вход ученика", isOn: $autoStudent)
            Text("Если СГО запросит вход, в дневнике откроется страница Госуслуг. При необходимости подтвердите вход и откройте «Дневник».").font(.footnote).foregroundStyle(.secondary)
            Toggle("Face ID или код iPhone", isOn: Binding(get: { gate.enabled }, set: { gate.verify(setting: $0) }))
                .disabled(gate.checking)
            Text("Блокирует приложение после сворачивания. Виджеты и уведомления остаются видимыми.").font(.footnote).foregroundStyle(.secondary)
            if !gate.message.isEmpty { Text(gate.message).font(.caption) }
        }
    }
}
