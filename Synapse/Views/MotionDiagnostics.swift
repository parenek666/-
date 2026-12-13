#if DEBUG
import SwiftUI
import UIKit
import QuartzCore

/// Opt-in pacing sample. CADisplayLink measures callback cadence, not completed GPU frames.
/// Only this label updates during measurement. No samples are transmitted or retained.
struct MotionDiagnostics: View {
    @Environment(\.scenePhase) private var phase
    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("-SynapseMotionStats"), phase == .active {
            DisplaySample()
                .frame(width: 213, height: 24)
                .clipShape(Capsule())
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .padding(.bottom, 5)
        }
    }
}

private struct DisplaySample: UIViewRepresentable {
    func makeCoordinator() -> Meter { Meter() }
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        label.textAlignment = .center
        label.text = "CADisplayLink"
        context.coordinator.start(label)
        return label
    }
    func updateUIView(_ uiView: UILabel, context: Context) {}
    static func dismantleUIView(_ uiView: UILabel, coordinator: Meter) { coordinator.stop() }

    @MainActor
    final class Meter: NSObject {
        private weak var label: UILabel?
        private var link: CADisplayLink?
        private var previous: CFTimeInterval?
        private var seconds: CFTimeInterval = 0
        private var samples = [Double]()
        func start(_ label: UILabel) {
            stop()
            self.label = label
            let timer = CADisplayLink(target: self, selector: #selector(step(_:)))
            let top = Float(UIScreen.main.maximumFramesPerSecond)
            timer.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, top), maximum: top, preferred: top)
            timer.add(to: .main, forMode: .common)
            link = timer
        }
        func stop() {
            link?.invalidate()
            link = nil
            previous = nil
            seconds = 0
            samples.removeAll(keepingCapacity: true)
        }
        @objc private func step(_ tick: CADisplayLink) {
            let time = tick.timestamp
            defer { previous = time }
            guard let last = previous, time > last else { return }
            seconds += time - last
            samples.append((time - last) * 1000)
            guard seconds >= 2 else { return }
            let p95 = samples.sorted()[max(0, Int(ceil(Double(samples.count) * 0.95)) - 1)]
            label?.text = String(format: "Link  %.1f Hz    P95  %.1f ms", Double(samples.count) / seconds, p95)
            samples.removeAll(keepingCapacity: true)
            seconds = 0
        }
    }
}
#endif
