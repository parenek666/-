import SwiftUI
import WebKit

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0x7934F6
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, opacity: 1)
    }
}
extension Font {
    static func synapse(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .custom("Manrope-ExtraLight", size: size, relativeTo: .body).weight(weight) }
}
struct DeepGlow: ViewModifier {
    var color: Color
    var intensity: Double
    func body(content: Content) -> some View {
        content.shadow(color: .white.opacity(intensity * 0.22), radius: 2)
            .shadow(color: color.opacity(intensity * 0.85), radius: 9)
            .shadow(color: color.opacity(intensity * 0.55), radius: 25)
            .shadow(color: color.opacity(intensity * 0.28), radius: 52)
    }
}
struct LocalSVG: UIViewRepresentable {
    var name: String
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration(); config.defaultWebpagePreferences.allowsContentJavaScript = false
        let w = WKWebView(frame: .zero, configuration: config); w.isOpaque = false; w.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false; w.scrollView.backgroundColor = .clear; w.isUserInteractionEnabled = false
        if let u = Bundle.main.url(forResource: name == "Orb" ? "Background" : name, withExtension: name == "Orb" ? "html" : "svg") { w.loadFileURL(u, allowingReadAccessTo: u.deletingLastPathComponent()) }
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
struct Atmosphere: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var drift = false
    var body: some View {
        let p = store.data.preferences
        GeometryReader { geo in
            ZStack {
                Color(hex: p.theme == .mist ? "ECECF2" : p.theme == .noir ? "09090E" : "100C23")
                if !p.theme.minimal {
                    if p.form == .orb && p.primaryHex == "7934F6" && p.secondaryHex == "FE80B8" {
                        LocalSVG(name: "Orb").opacity(p.atmosphere).frame(width: geo.size.width, height: geo.size.height)
                    } else {
                        Ellipse().fill(Color(hex: p.primaryHex)).frame(width: geo.size.width * 1.1, height: 420).blur(radius: 90).opacity(p.atmosphere * 0.75).offset(x: 60, y: -190)
                        Ellipse().fill(Color(hex: p.secondaryHex)).frame(width: 260, height: 430).blur(radius: 85).opacity(p.atmosphere * 0.5).offset(x: -160, y: 120)
                        if p.form != .none {
                            Ellipse().fill(RadialGradient(colors: [Color(hex: p.secondaryHex).opacity(0.7), Color(hex: p.primaryHex).opacity(0.3), .white.opacity(0.28)], center: .topLeading, startRadius: 4, endRadius: 280))
                                .overlay(Ellipse().stroke(.white.opacity(0.22), lineWidth: 0.7))
                                .frame(width: p.form == .ribbon ? 175 : 310, height: p.form == .lens ? 140 : p.form == .ribbon ? 480 : 310)
                                .rotationEffect(.degrees(p.form == .orb ? 0 : -28)).offset(x: 110, y: -170 + (drift ? 10 : 0)).opacity(p.atmosphere)
                        }
                    }
                } else {
                    Ellipse().fill(Color(hex: p.primaryHex)).frame(width: 290, height: 150).blur(radius: 70).opacity(p.atmosphere).offset(y: -90)
                }
            }
            .animation(!reduceMotion && p.motion ? .easeInOut(duration: 6).repeatForever(autoreverses: true) : nil, value: drift)
            .onAppear { drift = true }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
struct GlassCard<Content: View>: View {
    @EnvironmentObject var store: AppStore
    var content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if store.data.preferences.theme.minimal { RoundedRectangle(cornerRadius: 22).fill(.primary.opacity(0.035)) }
                else { RoundedRectangle(cornerRadius: 26).fill(.ultraThinMaterial).overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)) }
            }
    }
}
struct GlowTitle: View {
    @EnvironmentObject var store: AppStore
    var text: String
    var size: CGFloat = 36
    var body: some View {
        Text(text).font(.synapse(size, store.data.preferences.boldText ? .bold : .semibold))
            .modifier(DeepGlow(color: Color(hex: store.data.preferences.primaryHex), intensity: store.data.preferences.textGlow))
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}
struct PrimaryButton: View {
    @EnvironmentObject var store: AppStore
    var title: String
    var symbol: String = "arrow.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.synapse(15, .bold)).frame(maxWidth: .infinity).padding(.vertical, 17)
        }.foregroundStyle(Color(hex: "21152E"))
            .background(LinearGradient(colors: [Color(hex: "E9D9FF"), Color(hex: store.data.preferences.secondaryHex)], startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .shadow(color: Color(hex: store.data.preferences.primaryHex).opacity(0.25), radius: 20)
    }
}
struct Screen<Content: View>: View {
    var content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View { ZStack { Atmosphere(); ScrollView { VStack(alignment: .leading, spacing: 18) { content }.padding(24).padding(.bottom, 28) } }.scrollContentBackground(.hidden) }
}
struct EmptyCard: View {
    var title: String
    var detail: String
    var symbol: String
    var body: some View { GlassCard { Label(title, systemImage: symbol).font(.synapse(19, .bold)); Text(detail).font(.synapse(14, .medium)).foregroundStyle(.secondary).padding(.top, 8) } }
}
