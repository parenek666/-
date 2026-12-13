import SwiftUI

/// The stage controls the direction of travel, the order of the layers and the headline.
enum MotionEngine {
    enum Letter: Int, CaseIterable {
        case type, lift, roll, focus, wave, tracking, words, lines, hinge, ink, elastic, scan
    }

    enum Stage: Int, CaseIterable {
        case welcome, today, tasks, detail, calendar, inbox, material, profile, focus, plan, commands, books, editor, chat
        var headline: Letter {
            switch self {
            case .welcome: return .type
            case .today: return .lift
            case .tasks: return .roll
            case .detail: return .focus
            case .calendar: return .wave
            case .inbox: return .tracking
            case .material: return .words
            case .profile: return .hinge
            case .focus: return .elastic
            case .plan: return .scan
            case .commands: return .ink
            case .books: return .lines
            case .editor: return .lift
            case .chat: return .words
            }
        }
        // dx, dy, start angle, initial scale, spring duration
        var entry: Entry {
            switch self {
            case .welcome: return Entry(0, 22, -9, 0.94, 0.90)
            case .today: return Entry(0, 18, -4, 0.99, 0.73)
            case .tasks: return Entry(12, 8, 0, 1, 0.59)
            case .detail: return Entry(26, 0, -6, 0.98, 0.69)
            case .calendar: return Entry(-19, 0, 0, 1, 0.66)
            case .inbox: return Entry(0, -15, 5, 0.972, 0.78)
            case .material: return Entry(8, 5, 3, 1.015, 0.62)
            case .profile: return Entry(20, 0, -3, 0.99, 0.75)
            case .focus: return Entry(0, 0, 0, 0.92, 0.97)
            case .plan: return Entry(-8, 23, 3, 0.98, 0.82)
            case .commands: return Entry(0, -21, 0, 0.97, 0.52)
            case .books: return Entry(0, 14, -3, 0.965, 0.76)
            case .editor: return Entry(0, 10, 0, 0.995, 0.49)
            case .chat: return Entry(4, 7, 0, 1, 0.54)
            }
        }
    }

    struct Entry {
        let x, y: CGFloat
        let angle: Double
        let scale: CGFloat
        let duration: Double
        init(_ x: CGFloat, _ y: CGFloat, _ angle: Double, _ scale: CGFloat, _ duration: Double) {
            self.x = x
            self.y = y
            self.angle = angle
            self.scale = scale
            self.duration = duration
        }
    }

    static func delay(_ index: Int) -> Double { Double(min(6, max(0, index))) * 0.041 }
    static func allowed(_ p: Preferences, _ reduced: Bool) -> Bool { p.motion && !reduced && !p.quiet }
    static func fraction(_ progress: Double, rank: Double, spread: Double) -> Double {
        min(1, max(0, (progress - rank * spread) / (1 - spread)))
    }
    static func route(_ tab: Int) -> AnyTransition {
        let start: AnyTransition
        let end: AnyTransition
        switch tab {
        case 1:
            start = .offset(x: -16, y: 6)
            end = .scale(scale: 0.79, anchor: .leading).combined(with: .offset(x: -72, y: 0))
        case 2:
            start = .scale(scale: 1.035, anchor: .bottomLeading)
            end = .offset(x: -38, y: 86).combined(with: .scale(scale: 0.81, anchor: .bottomLeading))
        case 3:
            start = .scale(scale: 0.93, anchor: .bottomTrailing)
            end = .scale(scale: 0.76, anchor: .bottomTrailing).combined(with: .offset(x: 45, y: 45))
        case 4:
            start = .offset(x: 23, y: 0)
            end = .offset(x: 90, y: -16).combined(with: .scale(scale: 0.86, anchor: .trailing))
        default:
            start = .scale(scale: 0.97, anchor: .top)
            end = .scale(scale: 0.85, anchor: .top).combined(with: .offset(x: 0, y: 32))
        }
        return .asymmetric(insertion: start.combined(with: .opacity), removal: end.combined(with: .opacity))
    }
    static let response = Animation.spring(duration: 0.58, bounce: 0.13)
    static let number = Animation.spring(duration: 0.53, bounce: 0.18)
}

private struct MotionStageKey: EnvironmentKey {
    static let defaultValue = MotionEngine.Stage.today
}
extension EnvironmentValues {
    var motionStage: MotionEngine.Stage {
        get { self[MotionStageKey.self] }
        set { self[MotionStageKey.self] = newValue }
    }
}

// An affine stretch along the flight vector, centred on the rendered bounds.
// The deformed area is constant. SwiftUI can reverse an unfinished spring.
struct TravelStrain: GeometryEffect {
    var progress: CGFloat
    let x: CGFloat
    let y: CGFloat
    let power: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    static func envelope(_ t: CGFloat) -> CGFloat {
        func pulse(_ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            guard t > lower && t < upper else { return 0 }
            let v = sin(CGFloat.pi * (t - lower) / (upper - lower))
            return v * v
        }
        return -0.15 * pulse(0, 0.13) + pulse(0.06, 0.67)
            - 0.52 * pulse(0.6, 0.94) + 0.065 * pulse(0.92, 1)
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let length = x * x + y * y
        guard length > 0.001 else { return ProjectionTransform(CGAffineTransform.identity) }
        let along = 1 + Self.envelope(progress) * min(0.24, max(0, power))
        let across = 1 / along
        let k = (along - across) / length
        let a = across + k * x * x
        let b = k * x * y
        let d = across + k * y * y
        let tx = ((1 - a) * size.width - b * size.height) / 2
        let ty = ((1 - d) * size.height - b * size.width) / 2
        return ProjectionTransform(CGAffineTransform(a: a, b: b, c: b, d: d, tx: tx, ty: ty))
    }
}



private struct Arrival: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var entered = false
    let stage: MotionEngine.Stage
    let index: Int
    let row: Bool
    func body(content: Content) -> some View {
        let enabled = MotionEngine.allowed(store.data.preferences, reduced)
        let atStart = enabled && !entered
        let e = stage.entry
        let strength: CGFloat = row ? 0.57 : 1
        let anim = Animation.spring(duration: e.duration, bounce: stage == .focus ? 0.22 : 0.12)
            .delay(MotionEngine.delay(index))
        content
            .opacity(atStart ? (row ? 0.55 : 0.76) : 1)
            .scaleEffect(atStart ? (row ? 0.99 : e.scale) : 1, anchor: .top)
            .modifier(TravelStrain(progress: atStart ? 0 : 1, x: e.x,
                                    y: e.y + (row ? 8 : stage == .focus ? 1 : 0),
                                    power: row ? 0.048 : 0.022))
            .rotation3DEffect(.degrees(atStart && !row ? e.angle : 0),
                              axis: (x: 1, y: 0.24, z: 0), anchor: .top, perspective: 0.26)
            .offset(x: atStart ? e.x * strength : 0, y: atStart ? (e.y + (row ? 8 : 0)) * strength : 0)
            .animation(enabled ? anim : nil, value: entered)
            .onAppear { entered = true }
            .environment(\.motionStage, stage)
    }
}

@available(iOS 18.0, *)
private struct LetterRenderer: TextRenderer {
    var progress: Double
    let effect: MotionEngine.Letter
    let ranks: [Double]
    let sculpted: Bool
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        if progress >= 0.999 || ranks.count > 52 {
            if sculpted { PrismType().draw(layout: layout, in: &context) }
            else { for line in layout { context.draw(line) } }
            return
        }
        var index = 0
        for (row, line) in layout.enumerated() {
            for run in line {
                for glyph in run {
                    let rank = effect == .lines ? Double(row) / Double(max(1, layout.count - 1)) : (index < ranks.count ? ranks[index] : 1.0)
                    let spread = effect == .type ? 0.81 : 0.52
                    let t = MotionEngine.fraction(progress, rank: rank, spread: spread)
                    let k = CGFloat(pow(1 - t, 3))
                    let box = glyph.typographicBounds.rect
                    let h = box.height
                    var g = context
                    g.opacity = effect == .type ? min(1, t * 5) : min(1, t * 3.2)
                    g.translateBy(x: box.midX, y: box.midY)
                    let stretch = 1 + TravelStrain.envelope(CGFloat(t)) * 0.065
                    if effect == .words || effect == .scan || effect == .tracking {
                        g.scaleBy(x: stretch, y: 1 / stretch)
                    } else { g.scaleBy(x: 1 / stretch, y: stretch) }
                    switch effect {
                    case .type: g.translateBy(x: 0, y: 2 * k)
                    case .lift: g.translateBy(x: 0, y: 0.36 * h * k)
                    case .roll: g.translateBy(x: 0, y: -0.48 * h * k)
                    case .focus:
                        if k > 0.06 { g.addFilter(.blur(radius: 3 * k)) }
                        g.scaleBy(x: 1 + 0.08 * k, y: 1 + 0.08 * k)
                    case .wave: g.translateBy(x: 0, y: sin(CGFloat(index) * 0.94) * k * h * 0.31)
                    case .tracking: g.translateBy(x: (CGFloat(rank) - 0.5) * h * k, y: 0)
                    case .words: g.translateBy(x: -h * k * 0.3, y: 4 * k)
                    case .lines: g.translateBy(x: 0, y: h * k * 0.41)
                    case .hinge:
                        g.scaleBy(x: 1, y: 1 - k * 0.81)
                        g.rotate(by: .degrees(-11 * Double(k)))
                    case .ink: g.scaleBy(x: 1 - k * 0.41, y: 1 + k * 0.13)
                    case .elastic:
                        let zoom = 1 - CGFloat(cos(7 * t)) * 0.32 * k
                        g.scaleBy(x: zoom, y: zoom)
                    case .scan: g.translateBy(x: k * 14, y: 0)
                    }
                    g.translateBy(x: -box.midX, y: -box.midY)
                    g.draw(glyph, options: .disablesSubpixelQuantization)
                    index += 1
                }
            }
        }
    }
}

struct MotionText: View {
    @AppStorage("synapse.motion.style") private var pickedStyle = -1
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.motionStage) private var stage
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.dynamicTypeSize) private var fontSize
    @State private var progress = 0.0
    let text: String
    var style: MotionEngine.Letter? = nil
    var sculpted: Bool = false

    nonisolated static func ranks(_ value: String, _ style: MotionEngine.Letter) -> [Double] {
        let chars = Array(value.prefix(53))
        let count = max(1, chars.count - 1)
        if style == .words {
            var index = 0
            let ranks = chars.map { c in
                if c.isWhitespace { index += 1 }
                return Double(index)
            }
            return ranks.map { $0 / Double(max(1, index)) }
        }
        return chars.indices.map { i in
            let v = Double(i) / Double(count)
            switch style {
            case .tracking: return abs(v - 0.5) * 2
            case .scan: return 1 - v
            default: return v
            }
        }
    }

    var body: some View {
        let effect = MotionEngine.Letter(rawValue: pickedStyle) ?? style ?? stage.headline
        let enabled = MotionEngine.allowed(store.data.preferences, reduced) && !spoken && !fontSize.isAccessibilitySize && text.utf16.count <= 52
        Group {
            if !enabled {
                Text(text)
            } else if #available(iOS 18.0, *) {
                Text(text).textRenderer(LetterRenderer(progress: progress, effect: effect, ranks: Self.ranks(text, effect), sculpted: sculpted))
            } else {
                Text(text)
                    .offset(y: 8 * CGFloat(1 - progress))
                    .opacity(0.55 + 0.45 * progress)
                    .mask(alignment: .leading) {
                        GeometryReader { geo in
                            Rectangle().frame(width: geo.size.width * CGFloat(0.12 + 0.88 * progress))
                        }
                    }
            }
        }
        .accessibilityLabel(Text(text))
        .onAppear {
            guard enabled else { progress = 1; return }
            if !spoken && !text.isEmpty && text.count <= 64 { AudioManager.shared.play("text") }
            withAnimation(.linear(duration: effect == .type ? 0.82 : 0.73)) { progress = 1 }
        }
        .onChange(of: enabled) { _, allow in
            if !allow { progress = 1 }
        }
        .contentTransition(.interpolate)
        .animation(enabled ? MotionEngine.number : nil, value: text)
    }
}

private struct PulseScale: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let trigger: Bool
    func body(content: Content) -> some View {
        if MotionEngine.allowed(store.data.preferences, reduced) {
            content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { item, value in
                item.scaleEffect(x: 1 + (1 - value) * 0.63, y: value)
            } keyframes: { _ in
                KeyframeTrack(\.self) {
                    CubicKeyframe(CGFloat(0.918), duration: 0.11)
                    SpringKeyframe(CGFloat(1.052), duration: 0.25, spring: .snappy)
                    CubicKeyframe(CGFloat(1), duration: 0.18)
                }
            }
        } else { content }
    }
}

private struct LightPass: ViewModifier, Animatable {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func body(content: Content) -> some View {
        content.colorEffect(ShaderLibrary.synapseLight(.boundingRect, .float(Float(amount))),
                            isEnabled: amount > 0.001 && amount < 0.999)
    }
}
private struct LitSurface: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shine: CGFloat = 0
    func body(content: Content) -> some View {
        let allow = MotionEngine.allowed(store.data.preferences, reduced)
        content.modifier(LightPass(amount: allow ? shine : 1))
            .onAppear {
                if allow { withAnimation(.easeInOut(duration: 1.16).delay(0.12)) { shine = 1 } }
            }
    }
}

private struct MotionUpdate<Value: Equatable>: ViewModifier {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let value: Value
    let numeric: Bool
    func body(content: Content) -> some View {
        let allow = MotionEngine.allowed(store.data.preferences, reduced)
        content
            .contentTransition(numeric ? .numericText() : .interpolate)
            .animation(allow ? MotionEngine.number : nil, value: value)
    }
}

extension View {
    func motionStage(_ stage: MotionEngine.Stage, index: Int = 0) -> some View {
        modifier(Arrival(stage: stage, index: index, row: false))
    }
    func motionRow(_ stage: MotionEngine.Stage, _ index: Int) -> some View {
        modifier(Arrival(stage: stage, index: index, row: true))
    }
    func motionPulse(_ trigger: Bool) -> some View { modifier(PulseScale(trigger: trigger)) }
    func lightPass() -> some View { modifier(LitSurface()) }
    func motionUpdate<Value: Equatable>(_ value: Value, numeric: Bool = false) -> some View {
        modifier(MotionUpdate(value: value, numeric: numeric))
    }
}
