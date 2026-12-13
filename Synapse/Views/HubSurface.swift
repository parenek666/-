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
                "detail": open.isEmpty ? "" : "\(open.reduce(0) { $0 + $1.estimateMinutes }) мин",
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
    var haptics = 1
    private var enabled: Bool { defaults.object(forKey: "synapse.audio.on") as? Bool ?? true }
    private var level: Double { defaults.object(forKey: "synapse.audio.level") as? Double ?? 0.43 }
    var settings: [String:Any] { ["sound": enabled, "volume": level] }
    private let gaps: [String:Int] = ["hover": 129, "spin": 310, "roll": 79, "knock": 185, "key": 134, "tap": 86, "dial": 94, "flick": 410, "text": 510, "notice": 680, "loading": 600, "aiThink": 950, "check": 210, "launch": 1600]
    private let accents: [String:Int] = ["tap": 5, "drop": 8, "hold": 11, "roll": 4, "knock": 5, "reveal": 8, "sand": 8, "close": 5, "menu": 6, "hover": 4, "switchOn": 7, "switchOff": 6, "page": 4, "tab": 5, "select": 5, "check": 12, "flash": 9, "land": 7, "eclipse": 8, "aiReply": 6, "aiSend": 6, "notice": 7, "alarm": 12]
    private static let score = try? JSONDecoder().decode([String:[[Double]]].self, from: Data("""
    {"launch":[[146,147,0.68,0.23,0.09,0,0,0.47],[292,294,0.71,0.12,0.02,0,0.045,0.3],[438,440,0.83,0.09,0,0,0.122,0.22],[877,880,0.64,0.04,0,0,0.206,0.098]],"tap":[[268,142,0.071,0.32,0.11,0.08,0,0.44],[580,460,0.046,0.16,0.34,0.03,0.002,0.21]],"key":[[381,295,0.043,0.11,0.31,0.06,0,0.22]],"drop":[[213,116,0.14,0.21,0.15,0.046,0,0.52],[588,582,0.149,0.12,0.04,0,0.018,0.14]],"hover":[[488,432,0.079,0.13,0.18,0.04,0,0.21]],"back":[[485,364,0.133,0.06,0.15,0,0,0.25],[244,182,0.18,0.1,0.04,0.05,0.024,0.33]],"reveal":[[124,199,0.291,0.18,0.09,0.031,0,0.47],[298,435,0.298,0.03,0.2,0,0.015,0.27],[739,740,0.35,0.08,0.019,0,0.055,0.12]],"close":[[354,148,0.207,0.19,0.19,0.019,0,0.35],[171,109,0.195,0.22,0.07,0.07,0.04,0.4]],"menu":[[197,291,0.24,0.1,0.09,0.012,0,0.37],[440,444,0.27,0.12,0.05,0,0.032,0.24],[881,880,0.36,0.04,0,0,0.089,0.092]],"page":[[326,242,0.12,0.2,0.11,0.086,0,0.36],[589,587,0.14,0.05,0.04,0,0.017,0.19]],"tab":[[271,186,0.131,0.32,0.11,0.066,0,0.43],[436,440,0.184,0.12,0.04,0,0.031,0.17]],"select":[[362,300,0.098,0.19,0.12,0.073,0,0.39],[740,738,0.14,0.103,0.015,0,0.017,0.15]],"switchOn":[[248,174,0.069,0.17,0.12,0.16,0,0.42],[584,587,0.108,0.13,0.036,0.03,0.029,0.26]],"switchOff":[[367,321,0.078,0.11,0.08,0.063,0,0.31],[193,134,0.102,0.28,0.09,0.138,0.027,0.41]],"hold":[[148,218,0.241,0.15,0.04,0,0,0.42],[295,330,0.29,0.12,0.08,0,0.086,0.2]],"roll":[[296,188,0.056,0.22,0.15,0.049,0,0.28],[810,746,0.033,0.06,0.19,0.08,0,0.097]],"knock":[[234,130,0.093,0.37,0.09,0.079,0,0.31],[780,754,0.097,0.14,0.03,0,0.009,0.085]],"spin":[[180,250,0.204,0.12,0.47,0,0,0.21]],"wall":[[292,390,0.36,0.16,0.11,0,0,0.36],[582,587,0.56,0.14,0.03,0,0.094,0.21]],"shape":[[196,302,0.225,0.22,0.14,0.05,0,0.42],[492,489,0.299,0.11,0.02,0,0.06,0.22]],"gather":[[122,294,0.5,0.13,0.29,0,0,0.33],[261,398,0.52,0.11,0.88,0,0.036,0.55]],"flash":[[151,100,0.32,0.26,0.18,0.09,0,0.52],[585,587,0.41,0.13,0.04,0,0.029,0.19],[882,880,0.52,0.07,0.01,0,0.068,0.12]],"land":[[294,294,0.48,0.15,0.04,0.04,0,0.32],[440,441,0.55,0.13,0.018,0,0.038,0.23],[587,586,0.72,0.07,0.01,0,0.072,0.16]],"sand":[[790,136,0.73,0.02,0.97,0,0,0.35],[1260,355,0.62,0.03,0.97,0,0.177,0.23],[588,587,0.42,0.09,0.05,0,0.401,0.12]],"check":[[295,293,0.21,0.19,0.04,0.048,0,0.36],[587,588,0.347,0.08,0,0,0.036,0.23],[879,880,0.46,0.05,0,0,0.103,0.164]],"archive":[[275,144,0.119,0.1,0.4,0.06,0,0.37],[183,128,0.155,0.29,0.04,0.072,0.051,0.37]],"add":[[350,440,0.143,0.11,0.05,0.15,0,0.34],[739,741,0.16,0.1,0,0,0.023,0.17]],"search":[[431,584,0.17,0.19,0.03,0.1,0,0.246],[876,875,0.27,0.11,0.03,0,0.056,0.135]],"start":[[330,330,0.18,0.19,0.04,0.046,0,0.38],[494,494,0.262,0.14,0.02,0,0.059,0.31]],"pause":[[491,491,0.15,0.06,0.01,0.093,0,0.3],[329,329,0.227,0.12,0.02,0,0.065,0.33]],"alarm":[[440,440,0.52,0.16,0.04,0,0,0.4],[660,660,0.57,0.1,0,0,0.162,0.26],[880,880,0.81,0.068,0,0,0.295,0.18]],"enter":[[192,247,0.35,0.14,0.08,0,0,0.34],[370,369,0.48,0.12,0,0,0.077,0.24]],"eclipse":[[184,146,0.69,0.32,0.06,0,0,0.44],[220,220,0.71,0.22,0.05,0,0.057,0.19],[587,583,0.81,0.12,0.03,0,0.126,0.14]],"flick":[[325,151,0.21,0.18,0.46,0.011,0,0.21]],"dial":[[589,535,0.065,0.17,0.13,0.079,0,0.167]],"text":[[410,575,0.192,0.075,0.78,0,0,0.28],[879,881,0.153,0.045,0.24,0,0.027,0.088],[1175,1175,0.152,0.04,0.31,0,0.068,0.049]],"aiSend":[[232,291,0.216,0.12,0.11,0.062,0,0.33],[442,659,0.232,0.13,0.086,0,0.065,0.22]],"aiThink":[[196,220,0.391,0.17,0.17,0,0,0.22],[328,331,0.39,0.16,0.09,0,0.105,0.15]],"aiReply":[[328,330,0.45,0.17,0.03,0,0,0.3],[654,659,0.44,0.11,0.049,0,0.058,0.222],[988,987,0.51,0.04,0.08,0,0.132,0.135]],"loading":[[135,219,0.34,0.08,0.32,0,0,0.29],[430,438,0.29,0.19,0.28,0,0.046,0.127]],"loaded":[[293,295,0.23,0.08,0.07,0,0,0.32],[441,440,0.29,0.14,0.027,0,0.04,0.21]],"notice":[[392,392,0.43,0.13,0.04,0.028,0,0.31],[784,783,0.542,0.086,0.018,0,0.067,0.196],[1175,1173,0.57,0.06,0,0,0.083,0.086]],"wave":[[111,205,0.74,0.19,0.15,0,0,0.39],[325,588,0.97,0.16,0.92,0,0.06,0.59],[655,659,0.43,0.04,0.29,0,0.478,0.138]]}
    """.utf8))

    func launch() {
        guard !launched, UIApplication.shared.applicationState == .active else { return }
        launched = true
        play("launch", gain: 0.74)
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
            guard let audio = try? AVAudioPlayer(data: Self.render(notes)) else { return }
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

    private static func render(_ notes: [[Double]]) -> Data {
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


