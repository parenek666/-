import SwiftUI

struct DiaryPicker: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(0..<5, id: \.self) { i in
                    Button {
                        guard store.data.preferences.inkIndex != i else { dismiss(); return }
                        dismiss()
                        AudioManager.shared.play("gather")
                        store.updatePreferences { $0.diaryStyle = i }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: ["sun.max.fill","moon.fill","sparkles","water.waves","book.fill"][i])
                                .foregroundStyle(.white).frame(width: 40,height: 40)
                                .background(Color(hex: ["3279ED","373945","3F439A","087A71","B56B37"][i]).gradient, in: RoundedRectangle(cornerRadius: 13))
                            Text(["День","Ночь","Космос","Северное сияние","Бумага"][i]).foregroundStyle(.primary)
                            Spacer()
                            if i == store.data.preferences.inkIndex { Image(systemName: "checkmark") }
                        }
                    }.buttonStyle(InkPress())
                }
            }.navigationTitle("Цвет дневника").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct DiarySky: View {
    let space: Bool
    let moving: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !moving)) { tick in
            let time = moving ? tick.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                let w = size.width, h = size.height
                let a = CGFloat(sin(time * 0.21)), b = CGFloat(cos(time * 0.15))
                let center = CGPoint(x: w * (0.78 + a * 0.18), y: h * (0.2 + b * 0.09))
                let color = Color(hex: space ? "5068EF" : "13B993")
                ctx.fill(Path(CGRect(origin: .zero, size: size)),with: .radialGradient(Gradient(colors: [color.opacity(0.33),.clear]),center: center,startRadius: 0,endRadius: w * 0.96))
                if space {
                    for i in 1...96 {
                        let x = CGFloat((i * 193) % 997) / 997 * w
                        let y = CGFloat((i * 431) % 991) / 991 * h
                        let r = CGFloat(i % 3 + 1) * 0.56
                        let opacity = 0.43 + 0.25 * sin(time * 0.9 + Double(i))
                        ctx.fill(Path(ellipseIn: CGRect(x:x+a*r*7,y:y+b*r*4,width:r,height:r)),with:.color(.white.opacity(opacity)))
                    }
                    let planet = CGRect(x:w * 0.69 + a * 8,y:h * 0.14 + b * 9,width: w * 0.42,height: w * 0.42)
                    let light = CGPoint(x: planet.minX, y: planet.minY)
                    ctx.fill(Path(ellipseIn: planet),with:.radialGradient(Gradient(colors:[.cyan.opacity(0.46),color.opacity(0.21),.clear]),center:light,startRadius:0,endRadius:planet.width))
                } else {
                    for i in 0..<18 {
                        let d = CGFloat(i) * 5
                        var path = Path()
                        path.move(to: CGPoint(x: -10,y: h * 0.36 + d))
                        path.addCurve(to: CGPoint(x:w + 10,y:h * 0.14 + d), control1:CGPoint(x:w*0.36,y:h*(0.01+a*0.15)+d),control2:CGPoint(x:w*0.55,y:h*(0.62+b*0.18)-d))
                        ctx.stroke(path, with:.color(.mint.opacity(0.028)),lineWidth:7)
                    }
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct BookmarkFlight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) var reduced
    var i: Int
    var p: Preferences
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: p.inkIndex) { view, phase in
            let pulse: CGFloat = MotionEngine.allowed(p, reduced) ? CGFloat(phase) : 0
            let dx = CGFloat(i - 2)
            view.rotation3DEffect(.degrees(Double(pulse * dx * 36)),axis:(x: 0.3,y: 1,z: 0.15))
                .scaleEffect(1 + 0.18 * pulse)
                .offset(x: -dx * 18 * pulse,y: -pulse * (58 - abs(dx) * 12))
                .blur(radius: abs(1.1 * pulse))
                .shadow(color: p.accent.opacity(Double(max(0, 0.7 * pulse))),radius: abs(12 * pulse))
        } keyframes: { _ in
            CubicKeyframe(0.0, duration: 0.15 + Double(i) * 0.058)
            CubicKeyframe(1.0, duration: 0.42)
            SpringKeyframe(0.0, duration: 0.68, spring: .bouncy)
        }
    }
}

// A single, non-interactive canvas draws the refracted edge during a palette change.
struct InkWave: View {
    let index: Int
    let tint: Color
    var body: some View {
        Color.clear.keyframeAnimator(initialValue: 0.0, trigger: index) { base, t in
            base.overlay {
                if t > 0 && t < 1 { wave(CGFloat(t)) }
            }
        } keyframes: { _ in
            LinearKeyframe(0.0, duration: 0.18)
            CubicKeyframe(0.4, duration: 0.52)
            CubicKeyframe(1.0, duration: 0.92)
            LinearKeyframe(0.0, duration: 0)
        }
    }

    private func wave(_ t: CGFloat) -> some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let focus = CGPoint(x: w * 0.5, y: h - 48)
            let reach = hypot(h, w * 0.5)
            let radius = reach * t
            let intensity = Double(sin(t * .pi))
            let colors = Gradient(colors: [.clear, tint.opacity(0.12 * intensity), .white.opacity(0.24 * intensity), .clear])
            let light = GraphicsContext.Shading.radialGradient(colors, center: focus, startRadius: max(0, radius - 110), endRadius: radius + 14)
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: light)
            for i in 0..<33 {
                let angle = CGFloat(i) * 0.091 + 0.11
                let speed = 0.75 + CGFloat(i % 7) * 0.055
                let distance = radius * speed
                let x = cos(angle), y = -sin(angle)
                let tail = 5 + 28 * sin(t * .pi)
                var path = Path()
                path.move(to: CGPoint(x: focus.x + x * distance, y: focus.y + y * distance))
                path.addLine(to: CGPoint(x: focus.x + x * (distance + tail), y: focus.y + y * (distance + tail)))
                ctx.stroke(path, with: .color(tint.opacity(0.32 * intensity)), lineWidth: 1.4)
            }
        }
    }
}
