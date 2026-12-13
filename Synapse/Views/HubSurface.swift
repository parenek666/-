import SwiftUI
import WebKit
import UIKit
import AVFAudio

extension Preferences {
    static let sceneNames = ["Полярис", "Орбита", "Дюны", "Зефир", "Глубина", "Корона", "Импульс", "Ртуть", "Радар", "Роща", "Искра", "Квазар","Тишина","Линия","Сверхновая","Реактор","Штрих","Бумага","Пульсар","Спектр","Затмение"]
    static let sceneAccents = ["E6C6FF","ABFFE4","FFDB95","FFDCE6","B9ECFF","FFC69E","FFC0EA","E9EBFC","AEFBFF","DDFFAB","FFB8AA","E8C6FF","E4EBF7","EEEAF6","FFCFE8","BDFFF9","E3DFEB","F5F5FF","FFDEB8","B4FFF1","FFAD9A"]
    static let sceneLights = ["658AFF","15C29C","FF741F","E883BE","208CFF","E14160","9D52FF","858AA5","009FDD","589441","F14128","7950EF","A5B9CF","767282","825AFE","197DCD","706E8C","787886","F94077","5D62FF","DC172C"]
    var activeWall: Int {
        if activeScene == 20 {
            let wall = UserDefaults.standard.object(forKey: "synapse.motion.eclipse.wall") as? Int ?? -1
            return (0..<36).contains(wall) ? wall : 30
        }
        guard let i = wallIndex, (0..<36).contains(i) else {
            return [0,1,2,3,4,5,6,7,8,9,10,11,16,7,11,8,7,12,5,4,30][activeScene]
        }
        return i
    }
    var activeScene: Int {
        guard let i = sceneIndex, Self.sceneNames.indices.contains(i) else { return 0 }
        return i
    }
    mutating func selectScene(_ i: Int) {
        guard Self.sceneNames.indices.contains(i) else { return }
        sceneIndex = i
        theme = .prism
        primaryHex = Self.sceneAccents[i]
        secondaryHex = Self.sceneLights[i]
    }
}

struct SceneHome: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var failed = false
    @State private var revision = UUID()

    var body: some View {
        let p = store.data.preferences
        ZStack {
            Color(hex: "090623").ignoresSafeArea()
            if failed && !store.enteredScene {
                Button("Продолжить") { store.enterScene() }.buttonStyle(.borderedProminent)
            } else if failed {
                VStack(spacing: 18) {
                    Text("Synapse").font(.largeTitle.bold())
                    ForEach(Destination.allCases) { item in
                        Button(item.name, systemImage: item.glyph) { store.tab = item.id }
                    }
                    Button("Фокус", systemImage: "timer") { store.showFocus = true }
                    Button("Загрузить сцену ещё раз") { revision = UUID(); failed = false }
                }.buttonStyle(.bordered).foregroundStyle(.white)
            } else {
                TimelineView(.everyMinute) { tick in
                    SceneSurface(store: store, date: tick.date, preferences: p,
                                 visible: !p.diary && store.tab < 0 && !store.showFocus && phase == .active,
                                 quiet: reduced || p.quiet || !p.motion, failed: $failed)
                }.id(revision).ignoresSafeArea()
            }
        }
        .accessibilityHidden(store.tab >= 0)
    }
}

/// A bundled, network-free scene. Only commands and a small summary cross the boundary.
private struct SceneSurface: UIViewRepresentable {
    let store: AppStore
    let date: Date
    let preferences: Preferences
    let visible: Bool
    let quiet: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(owner: self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator, name: "synapse")
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.navigationDelegate = context.coordinator
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.allowsLinkPreview = false
        context.coordinator.webView = view
        if let page = Bundle.main.url(forResource: "Hub", withExtension: "html") {
            view.loadFileURL(page, allowingReadAccessTo: page)
        } else {
            DispatchQueue.main.async { failed = true }
        }
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.owner = self
        context.coordinator.refresh()
    }
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "synapse")
        uiView.navigationDelegate = nil
        uiView.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var owner: SceneSurface
        weak var webView: WKWebView?
        var ready = false
        var lastData: Data?
        // The layout can contain six personal thumbnails. Retain them only in local app storage.
        let lookKey = "synapse.motion.appearance.v2"
        var initialLook: String? = UserDefaults.standard.string(forKey: "synapse.motion.appearance.v2")
        init(owner: SceneSurface) { self.owner = owner }
        func refresh() {
            guard ready, let view = webView else { return }
            let p = owner.preferences, store = owner.store
            AudioManager.shared.haptics = p.haptics ?? 1
            let now = max(owner.date, Date())
            let open = store.pending
            var info: [String: Any] = ["title": open.isEmpty ? "Сегодня" : "Задания",
                "detail": open.isEmpty ? "" : Homework.total(open),
                "show": open.isEmpty ? "tab0" : "tab1"]
            if let focus = store.data.focus {
                let left = focus.left(at: now)
                info = ["title": focus.rest ? "Перерыв" : "Фокус", "show": "focus",
                        "detail": String(format: "%02d:%02d", left / 60, left % 60)]
                if let end = focus.deadline { info["end"] = end.timeIntervalSince1970 * 1000 }
            } else if let lesson = SchoolClock.current(store.effectiveLessons, at: now) {
                info = ["title": lesson.subject, "show": "tab0", "detail": lesson.room, "end": lesson.end.timeIntervalSince1970 * 1000]
            }
            var payload: [String: Any] = ["welcome": !store.enteredScene && store.tab < 0, "mode": p.activeScene, "wall": p.wallIndex ?? -1, "zone": p.timeZoneID, "info": info,
                "showHub": owner.visible, "visible": p.visibleTabs ?? [1,2,4], "quiet": owner.quiet]
            payload["audio"] = AudioManager.shared.settings
            if let look = initialLook { payload["look"] = look }
            guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
                  data != lastData else { return }
            lastData = data
            view.callAsyncJavaScript("window.configureScene(data)", arguments: ["data": payload], in: nil, in: .page) { [weak self] result in
                if case .failure = result { self?.owner.failed = true }
            }
        }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, message.name == "synapse",
                  let data = message.body as? [String: Any], let action = data["action"] as? String else { return }
            let store = owner.store
            switch action {
            case "audio":
                guard let enabled = data["sound"] as? Bool, let level = data["volume"] as? Double, level.isFinite else { return }
                AudioManager.shared.update(enabled, volume: level)
            case "playCue":
                guard let key = data["key"] as? String else { return }
                AudioManager.shared.play(key, speed: data["speed"] as? Double ?? 1, gain: data["gain"] as? Double ?? 1, pan: data["pan"] as? Double ?? 0)
            case "ready":
                ready = true
                lastData = nil
                refresh()
            case "diary":
                store.setDiary(true)
            case "open":
                guard !store.data.preferences.diary, store.tab < 0, !store.showFocus else { return }
                if let x = data["x"] as? Double, let y = data["y"] as? Double, x.isFinite, y.isFinite {
                    store.launchPoint = UnitPoint(x: min(1,max(0,x)), y: min(1,max(0,y)))
                }
                store.launchStyle = data["style"] as? Int ?? 0
                guard let id = data["id"] as? Int, (0...5).contains(id) else { return }
                if id == 5 { store.showFocus = true } else { store.tab = id }
            case "enter": store.enterScene()
            case "wall":
                guard let id = data["id"] as? Int, (-1...35).contains(id) else { return }
                store.updatePreferences { $0.wallIndex = id < 0 ? nil : id }
            case "look":
                guard let value = data["value"] as? String, value.utf8.count < 540_000,
                      let json = value.data(using: .utf8),
                      let choices = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return }
                UserDefaults.standard.set(choices["type"] as? Int ?? -1, forKey: "synapse.motion.style")
                UserDefaults.standard.set(choices["noirWall"] as? Int ?? -1, forKey: "synapse.motion.eclipse.wall")
                UserDefaults.standard.set(choices["iconMode"] as? Int ?? 1, forKey: "synapse.motion.icons")
                UserDefaults.standard.set(value, forKey: lookKey)
                initialLook = nil
            case "theme":
                guard let id = data["id"] as? Int, Preferences.sceneNames.indices.contains(id) else { return }
                store.updatePreferences { $0.selectScene(id) }
            default: break
            }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, !self.ready else { return }
                self.owner.failed = true
            }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { owner.failed = true }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { owner.failed = true }
    }
}



// Synthesizes a single short mono buffer per requested sound. No microphone or external assets.
@MainActor
final class AudioManager {
    static let shared = AudioManager()
    private let defaults = UserDefaults.standard
    private var players = [String:AVAudioPlayer]()
    private var last = [String:TimeInterval]()
    private var pending = [String: Task<Void, Never>]()
    private let impact = UIImpactFeedbackGenerator(style: .soft)
    private let tick = UISelectionFeedbackGenerator()
    private var lastPulse: TimeInterval = -1
    private var launched = false
    private var prepared = [String:Data]()
    var haptics = 1
    private var enabled: Bool { defaults.object(forKey: "synapse.audio.on") as? Bool ?? true }
    private var level: Double { defaults.object(forKey: "synapse.audio.level") as? Double ?? 0.43 }
    var settings: [String:Any] { ["sound": enabled, "volume": level] }
    private let gaps: [String:Int] = ["hover": 129, "spin": 310, "roll": 79, "knock": 185, "key": 134, "tap": 86, "dial": 94, "flick": 410, "text": 510, "notice": 680, "loading": 600, "aiThink": 950, "check": 210, "launch": 1600]
    private let accents: [String:Int] = ["tap": 5, "drop": 8, "hold": 11, "roll": 4, "knock": 5, "reveal": 8, "sand": 8, "close": 5, "menu": 6, "hover": 4, "switchOn": 7, "switchOff": 6, "page": 4, "tab": 5, "select": 5, "check": 12, "flash": 9, "land": 7, "eclipse": 8, "aiReply": 6, "aiSend": 6, "notice": 7, "alarm": 12]
    private static let score = try? JSONDecoder().decode([String:[[Double]]].self, from: Data("""
    {"launch":[[182.78,180.31,0.28,0.11,0.08,0.009,0,0.28],[276.64000000000004,271.70000000000005,0.2548,0.06,0.06,0,0.054,0.157],[368.03,365.56,0.24920000000000003,0.06,0.06,0,0.098,0.085]],"tap":[[358.68,147.0,0.059,0.13,0.06,0.09,0,0.39],[793.8000000000001,576.24,0.03245,0.08,0.23,0.04,0.004,0.094]],"key":[[451.4,273.8,0.07,0.13,0.06,0.09,0,0.39],[999.0000000000001,725.1999999999999,0.038500000000000006,0.08,0.23,0.04,0.004,0.094]],"drop":[[506.3,207.5,0.081,0.13,0.06,0.09,0,0.39],[1120.5,813.4,0.044550000000000006,0.08,0.23,0.04,0.004,0.094]],"hover":[[602.68,365.56,0.092,0.13,0.06,0.09,0,0.39],[1333.8000000000002,968.24,0.050600000000000006,0.08,0.23,0.04,0.004,0.094]],"back":[[321.32,98,0.27999999999999997,0.08,0.71,0.005,0,0.32],[476.44,343.48,0.16239999999999996,0.07,0.18,0.012,0.041999999999999996,0.22],[1113.54,1113.54,0.11479999999999999,0.05,0.11,0,0.0756,0.058]],"reveal":[[125,410.52000000000004,0.32,0.08,0.71,0.005,0,0.32],[534.92,385.64,0.1856,0.07,0.18,0.012,0.048,0.22],[1250.2199999999998,1250.2199999999998,0.13119999999999998,0.05,0.11,0,0.0864,0.058]],"close":[[429.2,98,0.36,0.08,0.71,0.005,0,0.32],[636.4,458.8,0.20879999999999999,0.07,0.18,0.012,0.054,0.22],[1487.3999999999999,1487.3999999999999,0.14759999999999998,0.05,0.11,0,0.09720000000000001,0.058]],"menu":[[125,163.02,0.24,0.08,0.71,0.005,0,0.32],[212.42,153.14,0.1392,0.07,0.18,0.012,0.036,0.22],[496.46999999999997,496.46999999999997,0.09839999999999999,0.05,0.11,0,0.0648,0.058]],"page":[[125,194.04000000000002,0.24,0.08,0.71,0.005,0,0.32],[252.84,182.28,0.1392,0.07,0.18,0.012,0.036,0.22],[590.9399999999999,590.9399999999999,0.09839999999999999,0.05,0.11,0,0.0648,0.058]],"tab":[[125,244.20000000000002,0.15,0.08,0.71,0.005,0,0.32],[318.2,229.4,0.087,0.07,0.18,0.012,0.0225,0.22],[743.6999999999999,743.6999999999999,0.06149999999999999,0.05,0.11,0,0.0405,0.058]],"select":[[506.3,307.1,0.059,0.13,0.06,0.09,0,0.39],[1120.5,813.4,0.03245,0.08,0.23,0.04,0.004,0.094]],"switchOn":[[602.68,365.56,0.07,0.13,0.06,0.09,0,0.39],[1333.8000000000002,968.24,0.038500000000000006,0.08,0.23,0.04,0.004,0.094]],"switchOff":[[675.88,277.0,0.081,0.13,0.06,0.09,0,0.39],[1495.8000000000002,1085.84,0.044550000000000006,0.08,0.23,0.04,0.004,0.094]],"hold":[[460.28,454.06,0.36000000000000004,0.11,0.08,0.009,0,0.28],[696.6400000000001,684.2,0.32760000000000006,0.06,0.06,0,0.054,0.157],[926.78,920.56,0.3204,0.06,0.06,0,0.098,0.085]],"roll":[[902.8,547.6,0.048,0.13,0.06,0.09,0,0.39],[1998.0000000000002,1450.3999999999999,0.026400000000000003,0.08,0.23,0.04,0.004,0.094]],"knock":[[301.34,123.5,0.059,0.13,0.06,0.09,0,0.39],[666.9000000000001,484.12,0.03245,0.08,0.23,0.04,0.004,0.094]],"spin":[[125,194.04000000000002,0.27999999999999997,0.08,0.71,0.005,0,0.32],[252.84,182.28,0.16239999999999996,0.07,0.18,0.012,0.041999999999999996,0.22],[590.9399999999999,590.9399999999999,0.11479999999999999,0.05,0.11,0,0.0756,0.058]],"wall":[[125,244.20000000000002,0.32,0.08,0.71,0.005,0,0.32],[318.2,229.4,0.1856,0.07,0.18,0.012,0.048,0.22],[743.6999999999999,743.6999999999999,0.13119999999999998,0.05,0.11,0,0.0864,0.058]],"shape":[[125,273.90000000000003,0.36,0.08,0.71,0.005,0,0.32],[356.9,257.3,0.20879999999999999,0.07,0.18,0.012,0.054,0.22],[834.1499999999999,834.1499999999999,0.14759999999999998,0.05,0.11,0,0.09720000000000001,0.058]],"gather":[[125,326.04,0.88,0.08,0.71,0.005,0,0.32],[424.84,306.28,0.5104,0.07,0.18,0.012,0.132,0.22],[992.9399999999999,992.9399999999999,0.36079999999999995,0.05,0.11,0,0.2376,0.058]],"flash":[[321.32,98,0.38,0.08,0.71,0.005,0,0.32],[476.44,343.48,0.22039999999999998,0.07,0.18,0.012,0.056999999999999995,0.22],[1113.54,1113.54,0.1558,0.05,0.11,0,0.10260000000000001,0.058]],"land":[[460.28,454.06,0.44000000000000006,0.11,0.08,0.009,0,0.28],[696.6400000000001,684.2,0.4004000000000001,0.06,0.06,0,0.054,0.157],[926.78,920.56,0.39160000000000006,0.06,0.06,0,0.098,0.085]],"sand":[[429.2,98,0.36,0.08,0.71,0.005,0,0.32],[636.4,458.8,0.20879999999999999,0.07,0.18,0.012,0.054,0.22],[1487.3999999999999,1487.3999999999999,0.14759999999999998,0.05,0.11,0,0.09720000000000001,0.058]],"check":[[301.34,182.78,0.092,0.13,0.06,0.09,0,0.39],[666.9000000000001,484.12,0.050600000000000006,0.08,0.23,0.04,0.004,0.094]],"archive":[[358.68,217.56,0.048,0.13,0.06,0.09,0,0.39],[793.8000000000001,576.24,0.026400000000000003,0.08,0.23,0.04,0.004,0.094]],"add":[[451.4,273.8,0.059,0.13,0.06,0.09,0,0.39],[999.0000000000001,725.1999999999999,0.03245,0.08,0.23,0.04,0.004,0.094]],"search":[[125,273.90000000000003,0.36,0.08,0.71,0.005,0,0.32],[356.9,257.3,0.20879999999999999,0.07,0.18,0.012,0.054,0.22],[834.1499999999999,834.1499999999999,0.14759999999999998,0.05,0.11,0,0.09720000000000001,0.058]],"start":[[602.68,365.56,0.081,0.13,0.06,0.09,0,0.39],[1333.8000000000002,968.24,0.044550000000000006,0.08,0.23,0.04,0.004,0.094]],"pause":[[675.88,409.96,0.092,0.13,0.06,0.09,0,0.39],[1495.8000000000002,1085.84,0.050600000000000006,0.08,0.23,0.04,0.004,0.094]],"alarm":[[460.28,454.06,0.28,0.11,0.08,0.009,0,0.28],[696.6400000000001,684.2,0.2548,0.06,0.06,0,0.054,0.157],[926.78,920.56,0.24920000000000003,0.06,0.06,0,0.098,0.085]],"enter":[[125,488.40000000000003,0.36,0.08,0.71,0.005,0,0.32],[636.4,458.8,0.20879999999999999,0.07,0.18,0.012,0.054,0.22],[1487.3999999999999,1487.3999999999999,0.14759999999999998,0.05,0.11,0,0.09720000000000001,0.058]],"eclipse":[[125,163.02,0.56,0.08,0.71,0.005,0,0.32],[212.42,153.14,0.32480000000000003,0.07,0.18,0.012,0.084,0.22],[496.46999999999997,496.46999999999997,0.2296,0.05,0.11,0,0.15120000000000003,0.058]],"flick":[[170.51999999999998,98,0.27999999999999997,0.08,0.71,0.005,0,0.32],[252.84,182.28,0.16239999999999996,0.07,0.18,0.012,0.041999999999999996,0.22],[590.9399999999999,590.9399999999999,0.11479999999999999,0.05,0.11,0,0.0756,0.058]],"dial":[[451.4,273.8,0.092,0.13,0.06,0.09,0,0.39],[999.0000000000001,725.1999999999999,0.050600000000000006,0.08,0.23,0.04,0.004,0.094]],"text":[[506.3,307.1,0.048,0.13,0.06,0.09,0,0.39],[1120.5,813.4,0.026400000000000003,0.08,0.23,0.04,0.004,0.094]],"aiSend":[[365.56,360.62,0.28,0.11,0.08,0.009,0,0.28],[553.2800000000001,543.4000000000001,0.2548,0.06,0.06,0,0.054,0.157],[736.06,731.12,0.24920000000000003,0.06,0.06,0,0.098,0.085]],"aiThink":[[409.96,404.42,0.32,0.11,0.08,0.009,0,0.28],[620.48,609.4000000000001,0.2912,0.06,0.06,0,0.054,0.157],[825.46,819.92,0.2848,0.06,0.06,0,0.098,0.085]],"aiReply":[[460.28,454.06,0.36000000000000004,0.11,0.08,0.009,0,0.28],[696.6400000000001,684.2,0.32760000000000006,0.06,0.06,0,0.054,0.157],[926.78,920.56,0.3204,0.06,0.06,0,0.098,0.085]],"loading":[[547.6,540.1999999999999,0.4,0.11,0.08,0.009,0,0.28],[828.8000000000001,814.0000000000001,0.36400000000000005,0.06,0.06,0,0.054,0.157],[1102.6,1095.2,0.35600000000000004,0.06,0.06,0,0.098,0.085]],"loaded":[[182.78,180.31,0.44000000000000006,0.11,0.08,0.009,0,0.28],[276.64000000000004,271.70000000000005,0.4004000000000001,0.06,0.06,0,0.054,0.157],[368.03,365.56,0.39160000000000006,0.06,0.06,0,0.098,0.085]],"notice":[[217.56,214.62,0.48000000000000004,0.11,0.08,0.009,0,0.28],[329.28000000000003,323.40000000000003,0.4368,0.06,0.06,0,0.054,0.157],[438.06,435.12,0.4272,0.06,0.06,0,0.098,0.085]],"wave":[[125,244.20000000000002,0.81,0.08,0.71,0.005,0,0.32],[318.2,229.4,0.4698,0.07,0.18,0.012,0.1215,0.22],[743.6999999999999,743.6999999999999,0.3321,0.05,0.11,0,0.21870000000000003,0.058]]}
    """.utf8))

    func launch() {
        guard !launched, UIApplication.shared.applicationState == .active else { return }
        launched = true
        play("launch", gain: 0.74)
        guard enabled, level > 0, let bank = Self.score else { return }
        Task { @MainActor in
            prepared = await Task.detached(priority: .utility) {
                bank.mapValues { AudioManager.render($0) }
            }.value
        }
    }
    func update(_ sound: Bool, volume: Double) {
        let v = min(max(volume,0),1)
        defaults.set(sound, forKey: "synapse.audio.on")
        defaults.set(v, forKey: "synapse.audio.level")
        if !sound || v == 0 { stop() }
        else { for player in players.values where player.isPlaying { player.setVolume(Float(v * 0.38), fadeDuration: 0.014) } }
    }
    func stop() {
        for job in pending.values { job.cancel() }
        pending.removeAll()
        for player in players.values { player.stop() }
    }
    func activity(_ key: String, active: Bool) {
        pending.removeValue(forKey: key)?.cancel()
        if !active {
            if let player = players[key], player.isPlaying { player.setVolume(0, fadeDuration: 0.04) }
            if key == "loading", let start = last[key], ProcessInfo.processInfo.systemUptime-start < 30 {
                last[key] = nil
                play("loaded")
            }
            return
        }
        guard enabled && level > 0 else { return }
        pending[key] = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(330)) } catch { return }
            self?.play(key)
            self?.pending[key] = nil
        }
    }
    func play(_ key: String, speed: Double = 1, gain: Double = 1, pan: Double = 0) {
        let now = ProcessInfo.processInfo.systemUptime
        guard UIApplication.shared.applicationState == .active,
              let notes = Self.score?[key],
              now - (last[key] ?? -1) >= Double(gaps[key] ?? 64)/1000 else { return }
        last[key] = now
        if let amount = accents[key], haptics != 0, now - lastPulse > 0.09 {
            lastPulse = now
            if amount <= 6 { tick.selectionChanged() }
            else { impact.impactOccurred(intensity: min(1, CGFloat(amount) * (haptics == 2 ? 0.072 : 0.043))) }
        }
        guard enabled, level > 0 else { return }
        let live = players.filter { $0.value.isPlaying }
        if live.count >= 4, live[key] == nil {
            if ["hover","roll","key","text","flick","dial","knock"].contains(key) { return }
            if let first = live.keys.min(by: { (last[$0] ?? 0) < (last[$1] ?? 0) }) { players[first]?.stop() }
        }
        let player: AVAudioPlayer
        if let cached = players[key] { player = cached }
        else {
            guard let audio = try? AVAudioPlayer(data: prepared[key] ?? Self.render(notes)) else { return }
            player = audio
            player.enableRate = true
            players[key] = player
        }
        if player.isPlaying { player.stop() }
        player.currentTime = 0
        player.rate = Float(max(0.72,min(speed,1.3)))
        let spread = ["aiSend":0.16,"aiReply":-0.16,"reveal":0.12,"close":-0.12,"gather":0.15,"land":-0.12]
        player.pan = Float(max(-0.48,min(pan + (spread[key] ?? 0),0.48)))
        player.volume = Float(level * 0.42 * max(0,min(gain,1.05)) / (1 + Double(live.count) * 0.24))
        player.play()
    }

    nonisolated private static func render(_ notes: [[Double]]) -> Data {
        let hz = 24000.0
        let duration = notes.map { $0[2]+$0[6] }.max() ?? 0
        var pcm = [Double](repeating: 0, count: Int(ceil(duration*hz)))
        var seed: UInt32 = 1975
        for n in notes {
            let count = Int(n[2]*hz), offset = Int(n[6]*hz)
            var phase = 0.0, low = 0.0, mid = 0.0
            for j in 0..<count {
                let t = Double(j)/Double(count), u = 1-t, sec = Double(j)/hz
                phase += 2*Double.pi*(n[1]+(n[0]-n[1])*u*u*u)/hz
                seed = seed &* 1664525 &+ 1013904223
                let noise = Double(seed)/2147483648 - 1
                low += 0.084*(noise-low)
                mid += 0.416*(noise-mid)
                let attack = min(1,sec/(n[4] > 0.6 ? 0.13 : 0.004))
                let env = attack*u*u*exp(-t*1.9)
                let tone = sin(phase) + n[3]*sin(phase*2.013)*exp(-4*t) + 0.06*sin(phase*3.89)
                let sustain = n[4] > 0.6 ? pow(max(0,sin(t*Double.pi)),1.4) : env
                let air = (mid-low)*n[4]*sustain
                let click = noise*n[5]*attack*exp(-210*sec)
                pcm[offset+j] += n[7]*(tone*env*(1-n[4])+air+click)
            }
        }
        var data = Data(capacity: 44+pcm.count*2)
        func word(_ x: Int) {
            data.append(UInt8(truncatingIfNeeded: x))
            data.append(UInt8(truncatingIfNeeded: x >> 8))
        }
        func dword(_ x: Int) { word(x); word(x >> 16) }
        data.append(contentsOf: "RIFF".utf8); dword(36+pcm.count*2)
        data.append(contentsOf: "WAVEfmt ".utf8); dword(16); word(1); word(1)
        dword(Int(hz)); dword(Int(hz)*2); word(2); word(16)
        data.append(contentsOf: "data".utf8); dword(pcm.count*2)
        for sample in pcm { word(Int(tanh(sample*1.3)*0.74*32767)) }
        return data
    }
}


