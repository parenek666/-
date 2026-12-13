import SwiftUI

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0xD2FA78
        self.init(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}
extension Preferences {
    var sceneHue: Double { let hues: [Double] = [0, -102, 105, 37, -53, 78, 18, -23, -88, -164, 106, 10, 0, 0, 20, -73, -23, 0, 82, -48, 80]; return hues[activeScene] }
    var chrome: Color { Color(hex: ["FFFFFF","191B20","0C132B","072725","FFFBF2"][inkIndex]) }
    var paper: Color {
        if diary { return Color(hex: ["F5F7FB","0C0D11","04091D","041918","F7EEDC"][inkIndex]) }
        switch theme {
        case .prism: return Color(hex: ["100B1B", "061A19", "1D0D09", "1C1021", "061328", "1D0811", "150D23", "121316", "031820", "0A1B11", "1E0806", "0E0824","15171A","101018","150924","001721","0B0B12","141217","160812","080E29","070204"][activeScene])
        case .porcelain: return Color(hex: "F6F2E9")
        case .mist: return Color(hex: "F3F4F6")
        case .chromatic: return Color(hex: "1A0F12")
        case .mono, .noir: return .black
        default: return Color(hex: "101210")
        }
    }
    var accent: Color {
        if diary { return Color(hex: ["1257BD","F4CC85","91CEFF","79EDD0","94431F"][inkIndex]) }
        let rgb = UInt64(primaryHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        let luminance = (0.2126 * Double((rgb >> 16) & 255) + 0.7152 * Double((rgb >> 8) & 255) + 0.0722 * Double(rgb & 255)) / 255
        return Color(hex: primaryHex).mixForContrast(luminance, onLight: theme.light)
    }
    var contrast: Color { skin.light ? .white : Color(hex: "11140D") }
    var quiet: Bool { economy == true || ProcessInfo.processInfo.isLowPowerModeEnabled }
    var gutter: CGFloat { compact == true ? 17 : 23 }
    var gap: CGFloat { compact == true ? 12 : 19 }
    func transition(_ reduced: Bool) -> Animation? {
        reduced || quiet || !motion ? nil : .spring(response: 0.36, dampingFraction: 0.86)
    }
}
private extension Color {
    func mixForContrast(_ y: Double, onLight: Bool) -> Color {
        if onLight && y > 0.42 { return Color(hex: "353730") }
        if !onLight && y < 0.53 { return Color(hex: "D8E9BB") }
        return self
    }
}
extension Font {
    static func synapse(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        let typeface = weight == .regular || weight == .medium ? "Jost-Regular" : "Jost-Bold"
        return .custom(typeface, size: max(13, size), relativeTo: size >= 26 ? .largeTitle : .body)
    }
}
struct Kicker: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        MotionText(text: title).font(.system(.subheadline, design: .rounded, weight: .bold))
            .tracking(0.12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
struct SynapseMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        for i in 0..<4 {
            let x = rect.width * CGFloat(i) / 5
            p.move(to: CGPoint(x: x, y: rect.height * (i == 3 ? 0.64 : 0.95)))
            p.addLine(to: CGPoint(x: x + rect.width * 0.34, y: rect.height * (i == 0 ? 0.36 : 0.05)))
        }
        return p
    }
}
struct DeepGlow: ViewModifier {
    var color: Color
    var intensity: Double
    func body(content: Content) -> some View {
        content.shadow(color: color.opacity(intensity * 0.42), radius: intensity > 0 ? 16 : 0)
    }
}
// The same folded line appears at three scales. No display link or offscreen web view.
struct Fold: View {
    let p: Preferences
    var phase: CGFloat = 0
    var body: some View {
        Canvas { context, size in
            guard p.form != .none, !p.quiet else { return }
            let w = size.width, h = size.height
            let count = p.skin.light ? 22 : 52
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [p.accent.opacity(0.06), Color(hex: p.secondaryHex), p.accent]),
                startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: w * 0.91, y: h * 0.22))
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count)
                var path = Path()
                path.move(to: CGPoint(x: -4, y: h * (0.75 + 0.24 * t)))
                let a: CGFloat = p.form == .lens ? 0.42 : p.form == .orb ? 0.92 : 0.68
                path.addCurve(to: CGPoint(x: w * 1.05, y: h * (0.02 + a * t)),
                    control1: CGPoint(x: w * (0.42 + phase), y: h * (1.3 - t * 1.3)),
                    control2: CGPoint(x: w * (0.57 + 0.32 * t), y: h * (-0.64 + t * 2.4)))
                context.stroke(path, with: shading, lineWidth: p.skin.light ? 0.75 : 0.9)
            }
        }.opacity(p.atmosphere).accessibilityHidden(true).allowsHitTesting(false)
    }
}
private struct PatternWall: View {
    let index: Int
    let moving: Bool
    private static let inks: [[String]] = [
        ["052546","116C88","0C9988","2944A1"], ["FFE3A7","FFA389","FFF5CC","FFCBD5"],
        ["081936","4757B4","884BAE","155599"], ["DFF4BD","7BE0BC","D5F7EA","90DB97"],
        ["5B1739","ED535C","6F2269","B43741"], ["D0EDF7","84CDFF","A5EEDC","C4BFFF"],
        ["23143D","773995","AB4E8E","2B3C88"], ["FDF7DF","FFC7AD","EEDDA8","FFF4EA"],
        ["041E2A","007E77","645727","034B3D"], ["CFE3F6","F0EEFF","D4CAFF","A6DFEC"]
    ]
    private static let motifs = ["paperplane","heart","globe.americas","leaf","cat","water.waves","music.note","cup.and.saucer","moon.stars","snowflake"]
    var body: some View {
        let colors = Self.inks[index].map { Color(hex: $0) }
        let ink = index.isMultiple(of: 2) ? Color.white : Color.black
        GeometryReader { area in
            ZStack {
                LinearGradient(colors: [colors[0], colors[3]], startPoint: .topLeading, endPoint: .bottomTrailing)
                ForEach(1..<4, id: \.self) { i in
                    RadialGradient(colors: [colors[i], colors[i].opacity(0.74), .clear],
                                   center: .center, startRadius: 0,
                                   endRadius: max(area.size.width, area.size.height) * 0.64)
                        .scaleEffect(1.35)
                        .phaseAnimator(moving ? [false, true] : [false]) { layer, phase in
                            let a = Double(index) + Double(i) * 1.86 + (phase ? 2.19 : 0)
                            layer.offset(x: CGFloat(cos(a)) * area.size.width * 0.36,
                                         y: CGFloat(sin(a)) * area.size.height * 0.34)
                        } animation: { _ in
                            .easeInOut(duration: 9 + Double(i) * 2.5)
                        }
                }
                Canvas { context, size in
                    let names = [Self.motifs[index], "sparkle", "pencil", "book.closed"]
                    let shapes = names.map { name in context.resolve(Image(systemName: name)) }
                    for row in 0...Int(size.height / 63) {
                        for col in 0...Int(size.width / 68) {
                            let n = row * 7 + col
                            var layer = context
                            let x = CGFloat(col) * 68 + (row.isMultiple(of: 2) ? 7 : 34)
                            let y = CGFloat(row) * 63 + 24
                            layer.translateBy(x: x, y: y)
                            layer.rotate(by: .degrees(sin(Double(n)) * 27))
                            let symbol = n.isMultiple(of: 3) ? 0 : (n + index) % shapes.count
                            layer.draw(shapes[symbol], at: .zero)
                        }
                    }
                }.foregroundStyle(ink).opacity(0.18)
            }.frame(width: area.size.width, height: area.size.height).clipped()
        }.accessibilityHidden(true)
    }
}

private struct NightWall: View {
    let index: Int
    let moving: Bool
    var body: some View {
        let colors = [["24050B","000000"],["83B3D8","101B2B"],["159E8A","180A35"],
                      ["EA601D","260409"],["117799","010A14"],["AC468E","120A40"]][index-30]
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !moving)) { tick in
            Canvas { canvas, size in
                let t = moving ? tick.date.timeIntervalSinceReferenceDate : 0
                let x = size.width, y = size.height
                let center = CGPoint(x: x * (0.5 + 0.23 * sin(t * 0.29)), y: y * (0.5 + 0.23 * cos(t * 0.35)))
                let ramp = Gradient(colors: [Color(hex: colors[0]),Color(hex: colors[1])])
                canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(ramp, center: center, startRadius: 0, endRadius: max(x,y)*0.84))
                if index == 34 {
                    for i in 0..<7 {
                        let phase = (Double(i)/7 + t/19).truncatingRemainder(dividingBy: 1)
                        let r = max(x,y) * phase
                        let frame = CGRect(x: x/2-r, y: y/2-0.65*r, width: r*2, height: r*1.3)
                        canvas.stroke(Path(ellipseIn: frame), with: .color(.white.opacity(0.25*sin(phase * .pi))), lineWidth: 1)
                    }
                } else {
                    for i in 0..<(index == 30 ? 18 : 76) {
                        let n = Double(i)
                        let u = (n*0.61803).truncatingRemainder(dividingBy: 1)
                        let v = (n*0.437 + t*(0.012+u*0.021)).truncatingRemainder(dividingBy: 1)
                        let cx = u*x + 16*sin(t*0.42+n)
                        let cy = (index == 31 ? v : 1-v)*y
                        let r = 1.1 + u*2.9
                        let ink: Color = index == 33 ? .orange : index == 30 ? .red : .white
                        canvas.fill(Path(ellipseIn: CGRect(x: cx, y: cy, width: r, height: r)), with: .color(ink.opacity(0.32+0.19*sin(t+n))))
                    }
                }
            }
        }
    }
}



private struct MovingWall: View {
    let index: Int
    let moving: Bool
    var body: some View {
        if (30..<36).contains(index) {
            NightWall(index: index, moving: moving)
        } else if (20..<30).contains(index) {
            PatternWall(index: index - 20, moving: moving)
        } else {
            PhotoWall(index: index, moving: moving)
        }
    }
}



private struct PhotoWall: View {
    let index: Int
    let moving: Bool
    var body: some View {
        let wall = Image("Wave\(index)").resizable().scaledToFill()
        if moving {
            wall.phaseAnimator([false, true]) { image, phase in
                image.scaleEffect(phase ? 1.18 : 1.09)
                    .rotationEffect(.degrees(phase ? 2 : -2))
                    .offset(x: phase ? 9 : -9, y: phase ? -12 : 12)
            } animation: { _ in
                .easeInOut(duration: 12.0 + Double(index % 5) * 2.0)
            }
        } else {
            wall
        }
    }
}
struct Atmosphere: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject var store: AppStore
    var body: some View {
        let p = store.data.preferences
        ZStack {
            p.paper
            if p.diary && [2,3].contains(p.inkIndex) {
                DiarySky(space: p.inkIndex == 2, moving: MotionEngine.allowed(p, reduced) && phase == .active)
            }
            if p.skin == .prism && p.form != .none {
                GeometryReader { geo in
                    MovingWall(index: p.activeWall, moving: p.motion && !reduced && !p.quiet && phase == .active)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped().opacity(p.quiet ? 0.16 : (p.activeWall >= 20 ? 0.38 : 0.50) * p.atmosphere)
                        .id(p.activeWall)
                        .transition(.opacity.combined(with: .scale(scale: 1.05)))
                        .animation(MotionEngine.allowed(p, reduced) ? .easeInOut(duration: 0.84) : nil, value: p.activeWall)
                }
            }
            if !p.diary && !p.quiet && p.form != .none {
                RadialGradient(colors: [Color(hex: p.secondaryHex).opacity(p.atmosphere * (p.skin == .prism ? 0.62 : p.skin == .chromatic ? 0.37 : 0.14)), .clear],
                    center: UnitPoint(x: 1.04, y: 0.16), startRadius: 0, endRadius: 370)
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
struct SectionBlock<Content: View>: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        let animateScroll = !store.data.preferences.diary && MotionEngine.allowed(store.data.preferences, reduced)
        VStack(alignment: .leading, spacing: 10) {
            LinearGradient(colors: [store.data.preferences.accent.opacity(0.55), .secondary.opacity(0.16), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 1).padding(.bottom, 7).accessibilityHidden(true)
            content
        }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .scrollTransition(.interactive, axis: .vertical) { block, phase in
                block.opacity(animateScroll && !phase.isIdentity ? 0.88 : 1)
                    .scaleEffect(x: animateScroll && !phase.isIdentity ? 0.991 : 1,
                                 y: animateScroll && !phase.isIdentity ? 1.004 : 1)
                    .rotation3DEffect(.degrees(animateScroll ? phase.value * -5 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.2)
                    .blur(radius: animateScroll ? abs(CGFloat(phase.value)) * 0.75 : 0)
                    .offset(y: animateScroll ? CGFloat(phase.value) * 4 : 0)
            }
    }
}
struct GlowTitle: View {
    @EnvironmentObject var store: AppStore
    var text: String
    var size: CGFloat = 36
    @ScaledMetric(relativeTo: .largeTitle) var scale: CGFloat = 1
    var body: some View {
        let p = store.data.preferences
        let font: Font = p.skin == .prism
            ? .custom(p.boldText ? "Jost-Bold" : "Jost-Regular", fixedSize: size * scale)
            : .system(size: size * scale, weight: p.boldText ? .bold : .medium, design: p.skin == .porcelain ? .serif : .default)
        MotionText(text: text, sculpted: p.skin == .prism && !p.quiet).font(font).tracking(-0.8).prismHeading(p)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}
struct InkPress: ButtonStyle {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeBody(configuration: Configuration) -> some View {
        let enabled = MotionEngine.allowed(store.data.preferences, reduced)
        let down = configuration.isPressed && enabled
        let spring = Animation.spring(response: down ? 0.17 : 0.31, dampingFraction: down ? 0.9 : 0.74)
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(x: down ? 1.006 : 1, y: down ? 0.963 : 1)
            .rotation3DEffect(.degrees(down ? 3 : 0), axis: (x: 1, y: 0, z: 0))
            .blur(radius: down ? 0.35 : 0)
            .offset(y: down ? 1.6 : 0)
            .animation(enabled ? spring : nil, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, down in if down { AudioManager.shared.play("tap") } }
    }
}
struct PrimaryButton: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.isEnabled) var enabled
    var title: String
    var symbol: String = "arrow.right"
    var action: () -> Void
    var body: some View {
        let p = store.data.preferences
        Button(action: action) {
            HStack { Text(title).contentTransition(.interpolate); Spacer(); Image(systemName: symbol).contentTransition(.symbolEffect(.replace)) }.motionUpdate(title)
                .font(.system(.body, design: .rounded, weight: .bold)).padding(.horizontal, 21).padding(.vertical, 16)
                .frame(minHeight: 50).foregroundStyle(p.contrast)
                .background {
                    if p.skin == .prism {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [.white, p.accent, p.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(LinearGradient(colors: [.white.opacity(0.8), .clear, .white.opacity(0.36)], startPoint: .top, endPoint: .bottom)))
                            .shadow(color: Color(hex: p.secondaryHex).opacity(0.65), radius: 0, y: 3)
                            .shadow(color: p.quiet ? .clear : p.accent.opacity(0.24), radius: 12, y: 6)
                    } else { RoundedRectangle(cornerRadius: p.skin == .mono ? 2 : 15).fill(p.accent) }
                }
        }.buttonStyle(InkPress()).opacity(enabled ? 1 : 0.42).motionUpdate(enabled).motionRow(.editor, 3)
    }
}
private extension MotionEngine.Stage {
    var light: Color {
        switch self {
        case .today: return Color(hex: "FFAC53")
        case .calendar, .plan: return Color(hex: "429BFC")
        case .focus: return Color(hex: "FF4565")
        case .inbox, .material: return Color(hex: "26E2C2")
        case .detail, .tasks, .editor: return Color(hex: "9962FA")
        case .commands, .profile, .books: return Color(hex: "76BBFF")
        case .welcome, .chat: return Color(hex: "FFA0CA")
        }
    }
}

struct Screen<Content: View>: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduced
    let stage: MotionEngine.Stage
    var content: Content
    init(_ stage: MotionEngine.Stage = .today, @ViewBuilder content: () -> Content) {
        self.stage = stage
        self.content = content()
    }
    var body: some View {
        let p = store.data.preferences
        ZStack {
            Atmosphere()
            if p.skin == .prism && !p.quiet {
                RadialGradient(colors: [stage.light.opacity(p.atmosphere * 0.26), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: 335)
                    .ignoresSafeArea().allowsHitTesting(false)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: p.gap) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, p.gutter).padding(.top, 14).padding(.bottom, 28)
                    .background {
                        if p.skin == .prism {
                            let panel = RoundedRectangle(cornerRadius: 31, style: .continuous)
                            panel.fill(LinearGradient(colors: [Color(hex: "201F30").opacity(0.56),
                                                               Color(hex: "090A14").opacity(0.85)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(panel.strokeBorder(LinearGradient(colors: [.white.opacity(0.19), .clear],
                                                                          startPoint: .top, endPoint: .center)))
                                .padding(.horizontal, 6).allowsHitTesting(false)
                        }
                    }
                    .buttonStyle(InkPress())
                    .motionStage(stage)
            }.scrollDismissesKeyboard(.interactively)
        }.scrollContentBackground(.hidden)
            .animation(p.transition(reduced), value: store.busy)
            .animation(p.transition(reduced), value: store.aiBusy)
    }
}
struct EmptyCard: View {
    var title: String
    var detail: String
    var symbol: String
    var body: some View {
        SectionBlock {
            Label(title, systemImage: symbol).font(.synapse(19, .bold))
            Text(detail).font(.body).foregroundStyle(.secondary)
        }
    }
}

// Keep glyph layout and accessibility native. Large labels have a deeper edge.
@available(iOS 18.0, *)
struct PrismType: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let height = line.typographicBounds.rect.height
            let steps = height > 60 ? 5 : height > 27 ? 3 : 1
            for i in (1...steps).reversed() {
                var edge = context
                edge.translateBy(x: 0, y: CGFloat(i) * 0.72)
                edge.opacity = steps == 1 ? 0.44 : 0.94
                edge.addFilter(.brightness(-0.18 - Double(i) * 0.105))
                edge.draw(line)
            }
            context.draw(line)
        }
    }
}

extension View {
    @ViewBuilder func prismType(_ p: Preferences) -> some View {
        if p.skin == .prism && !p.quiet {
            if #available(iOS 18.0, *) { self.textRenderer(PrismType()) }
            else { self.shadow(color: .black.opacity(0.52), radius: 0, y: 1) }
        } else { self }
    }
    @ViewBuilder func prismHeading(_ p: Preferences) -> some View {
        if p.skin == .prism && !p.quiet {
            self.foregroundStyle(LinearGradient(colors: [.white, p.accent, .white], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Color(hex: p.secondaryHex).opacity(0.8), radius: 0, y: 2)
                .shadow(color: Color.black.opacity(0.46), radius: 2, y: 5)
        } else { self }
    }
    @ViewBuilder func prismFace(_ p: Preferences) -> some View {
        if p.skin == .prism && !p.quiet {
            self.foregroundStyle(LinearGradient(colors: [.white, p.accent, .white], startPoint: .topLeading, endPoint: .bottomTrailing))
                .prismType(p)
                .shadow(color: Color(hex: p.secondaryHex).opacity(0.8), radius: 0, y: 2)
                .shadow(color: Color.black.opacity(0.46), radius: 2, y: 5)
        } else { self }
    }
}

struct CrystalArt: View {
    var index: Int
    let p: Preferences
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var tilt: Double = 0
    var body: some View {
        Image("Crystal\(index)").resizable().scaledToFit().hueRotation(.degrees(p.sceneHue)).lightPass()
            .shadow(color: p.accent.opacity(0.27), radius: 15, y: 9)
            .scaleEffect(x: 1 + CGFloat(abs(tilt)) * 0.002, y: 1 - CGFloat(abs(tilt)) * 0.0016)
            .rotation3DEffect(.degrees(tilt), axis: (x: 0.4, y: 1, z: 0.1))
            .simultaneousGesture(DragGesture(minimumDistance: 1)
                .onChanged { v in
                    guard !reduced && p.motion && !p.quiet else { return }
                    tilt = max(-32, min(32, Double(v.translation.width) * 0.6))
                }.onEnded { _ in
                    let snap = Animation.spring(response: 0.67, dampingFraction: 0.56)
                    withAnimation(MotionEngine.allowed(p, reduced) ? snap : nil) { tilt = 0 }
                })
            .accessibilityHidden(true)
    }
}

struct AudibleSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: Binding(get: { configuration.isOn }, set: { value in
            configuration.isOn = value
            AudioManager.shared.play(value ? "switchOn" : "switchOff")
        })) { configuration.label }.toggleStyle(.switch)
    }
}
