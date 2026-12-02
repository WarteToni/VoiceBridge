import AppKit
import QuartzCore

public final class LiveWaveformView: NSView {
    private var barLayers: [CALayer] = []
    private let barCount = 4

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupBars()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupBars() {
        guard let root = layer else { return }
        let width: CGFloat = 3
        let spacing: CGFloat = 3
        let heights: [CGFloat] = [7, 13, 10, 6]
        for i in 0..<barCount {
            let bar = CALayer()
            bar.backgroundColor = NSColor.systemCyan.cgColor
            bar.cornerRadius = width / 2
            let x = CGFloat(i) * (width + spacing)
            let h = heights[i]
            bar.frame = CGRect(x: x, y: (16 - h) / 2, width: width, height: h)
            root.addSublayer(bar)
            barLayers.append(bar)
        }
    }

    public func setAnimating(_ animating: Bool, color: NSColor) {
        let targetScales: [CGFloat] = [1.8, 0.55, 1.5, 2.0]
        let durations: [CFTimeInterval] = [0.42, 0.34, 0.48, 0.38]

        for (index, bar) in barLayers.enumerated() {
            bar.backgroundColor = color.cgColor
            bar.removeAllAnimations()
            if animating {
                let anim = CABasicAnimation(keyPath: "transform.scale.y")
                anim.fromValue = 0.65
                anim.toValue = targetScales[index]
                anim.duration = durations[index]
                anim.autoreverses = true
                anim.repeatCount = .infinity
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                anim.beginTime = CACurrentMediaTime() + Double(index) * 0.08
                bar.add(anim, forKey: "pulse")
            }
        }
    }
}
