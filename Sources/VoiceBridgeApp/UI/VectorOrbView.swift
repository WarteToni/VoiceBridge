import AppKit
import QuartzCore

/// Pure vector (CAShapeLayer + CAGradientLayer + CGPath) circular status orb
/// matching Doubao's minimal dark-glass aesthetic at crisp resolution on any Retina display.
@MainActor
public final class VectorOrbView: NSView {
    public enum Mode: Equatable {
        case listening(label: String, compatibleWarning: Bool)
        case working(label: String, compatibleWarning: Bool)
        case success
        case warning
        case error
    }

    private let trackRing = CAShapeLayer()
    private let arcContainer = CALayer()
    private let arcGradient = CAGradientLayer()
    private let arcMask = CAShapeLayer()
    private let pulseRing = CAShapeLayer()
    private let glyphLayer = CAShapeLayer()
    private let waveBarLayers: [CAShapeLayer] = (0..<3).map { _ in CAShapeLayer() }
    private let centerLabel = NSTextField(labelWithString: "")
    private let cornerDot = CAShapeLayer()

    private var currentMode: Mode?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupLayers()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupLayers()
    }

    public override func layout() {
        super.layout()
        layoutVectorPaths()
    }

    public func setMode(_ mode: Mode) {
        let modeChanged = (currentMode != mode)
        currentMode = mode
        layoutVectorPaths()

        // Reset animations before applying new mode
        if modeChanged {
            arcContainer.removeAllAnimations()
            pulseRing.removeAllAnimations()
            glyphLayer.removeAllAnimations()
            for bar in waveBarLayers {
                bar.removeAllAnimations()
            }
        }

        switch mode {
        case .listening(_, let isCompatible):
            centerLabel.isHidden = true
            glyphLayer.isHidden = true
            waveBarLayers.forEach { $0.isHidden = false }

            trackRing.strokeColor = NSColor.white.withAlphaComponent(0.16).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                NSColor(calibratedRed: 0.28, green: 0.52, blue: 1.0, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.30, green: 0.88, blue: 1.0, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.58, green: 0.42, blue: 1.0, alpha: 1).cgColor
            ]
            arcContainer.isHidden = false

            pulseRing.isHidden = false
            pulseRing.strokeColor = NSColor(calibratedRed: 0.32, green: 0.84, blue: 1.0, alpha: 0.55).cgColor
            startPulseAnimation()
            startWaveformAnimations()

            cornerDot.isHidden = false
            cornerDot.fillColor = (isCompatible ? NSColor.systemOrange : NSColor.systemGreen).cgColor

        case .working(let label, let isCompatible):
            waveBarLayers.forEach { $0.isHidden = true }
            glyphLayer.isHidden = true
            pulseRing.isHidden = true

            centerLabel.stringValue = compactLabel(label)
            centerLabel.textColor = NSColor.white.withAlphaComponent(0.95)
            centerLabel.isHidden = false

            trackRing.strokeColor = NSColor.white.withAlphaComponent(0.14).cgColor
            arcMask.strokeStart = 0.05
            arcMask.strokeEnd = 0.72
            arcGradient.colors = [
                NSColor(calibratedRed: 0.32, green: 0.88, blue: 1.0, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.40, green: 0.48, blue: 1.0, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.64, green: 0.38, blue: 0.98, alpha: 0.35).cgColor
            ]
            arcContainer.isHidden = false
            startSpinAnimation()

            cornerDot.isHidden = false
            cornerDot.fillColor = (isCompatible ? NSColor.systemOrange : NSColor.systemGreen).cgColor

        case .success:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true
            cornerDot.isHidden = true

            trackRing.strokeColor = NSColor.systemGreen.withAlphaComponent(0.22).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                NSColor(calibratedRed: 0.18, green: 0.84, blue: 0.50, alpha: 1).cgColor,
                NSColor(calibratedRed: 0.32, green: 0.92, blue: 0.62, alpha: 1).cgColor
            ]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = NSColor(calibratedRed: 0.30, green: 0.95, blue: 0.60, alpha: 1).cgColor
            glyphLayer.path = makeCheckmarkPath(in: bounds)
            animateGlyphStroke()

        case .warning:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true
            cornerDot.isHidden = true

            trackRing.strokeColor = NSColor.systemOrange.withAlphaComponent(0.24).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                NSColor.systemOrange.cgColor,
                NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.24, alpha: 1).cgColor
            ]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = NSColor.systemOrange.cgColor
            glyphLayer.path = makeExclamationPath(in: bounds)
            glyphLayer.strokeEnd = 1.0

        case .error:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true
            cornerDot.isHidden = true

            trackRing.strokeColor = NSColor.systemRed.withAlphaComponent(0.24).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                NSColor.systemRed.cgColor,
                NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.42, alpha: 1).cgColor
            ]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = NSColor.systemRed.cgColor
            glyphLayer.path = makeExclamationPath(in: bounds)
            glyphLayer.strokeEnd = 1.0
        }
    }

    public func stopAnimations() {
        arcContainer.removeAllAnimations()
        pulseRing.removeAllAnimations()
        glyphLayer.removeAllAnimations()
        for bar in waveBarLayers {
            bar.removeAllAnimations()
        }
    }

    // MARK: - Setup & Pure Vector Geometry

    private func setupLayers() {
        wantsLayer = true
        guard let root = layer else { return }

        pulseRing.fillColor = NSColor.clear.cgColor
        pulseRing.lineWidth = 1.5
        pulseRing.isHidden = true
        root.addSublayer(pulseRing)

        trackRing.fillColor = NSColor.clear.cgColor
        trackRing.lineWidth = 2.0
        root.addSublayer(trackRing)

        arcMask.fillColor = NSColor.clear.cgColor
        arcMask.strokeColor = NSColor.white.cgColor
        arcMask.lineWidth = 2.2
        arcMask.lineCap = .round

        arcGradient.startPoint = CGPoint(x: 0, y: 0)
        arcGradient.endPoint = CGPoint(x: 1, y: 1)
        arcGradient.mask = arcMask
        arcContainer.addSublayer(arcGradient)
        root.addSublayer(arcContainer)

        glyphLayer.fillColor = NSColor.clear.cgColor
        glyphLayer.lineWidth = 2.2
        glyphLayer.lineCap = .round
        glyphLayer.lineJoin = .round
        glyphLayer.isHidden = true
        root.addSublayer(glyphLayer)

        for bar in waveBarLayers {
            bar.fillColor = NSColor(calibratedRed: 0.42, green: 0.88, blue: 1.0, alpha: 0.96).cgColor
            bar.isHidden = true
            root.addSublayer(bar)
        }

        cornerDot.isHidden = true
        root.addSublayer(cornerDot)

        centerLabel.font = .systemFont(ofSize: 10, weight: .bold)
        centerLabel.alignment = .center
        centerLabel.textColor = .white
        centerLabel.isHidden = true
        centerLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(centerLabel)

        NSLayoutConstraint.activate([
            centerLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func layoutVectorPaths() {
        let rect = bounds
        guard rect.width > 0, rect.height > 0 else { return }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - 4.5
        let circlePath = CGPath(
            ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2),
            transform: nil
        )

        trackRing.frame = rect
        trackRing.path = circlePath

        pulseRing.frame = rect
        pulseRing.path = circlePath

        arcContainer.frame = rect
        arcGradient.frame = rect
        arcMask.frame = rect
        arcMask.path = circlePath

        glyphLayer.frame = rect

        // 3 pure-vector pill bars centered inside the orb
        let barW: CGFloat = 2.6
        let barSpacing: CGFloat = 2.8
        let totalW = barW * 3 + barSpacing * 2
        let startX = center.x - totalW / 2
        let baseHeights: [CGFloat] = [7.0, 12.5, 8.0]
        for (idx, bar) in waveBarLayers.enumerated() {
            let h = baseHeights[idx]
            let x = startX + CGFloat(idx) * (barW + barSpacing)
            bar.bounds = CGRect(x: 0, y: 0, width: barW, height: h)
            bar.position = CGPoint(x: x + barW / 2, y: center.y)
            bar.path = CGPath(roundedRect: bar.bounds, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        }

        // Tiny crisp vector status dot on bottom-right edge of the ring
        let dotSize: CGFloat = 5.2
        let dotX = center.x + radius * 0.72 - dotSize / 2
        let dotY = center.y - radius * 0.72 - dotSize / 2
        cornerDot.frame = CGRect(x: dotX, y: dotY, width: dotSize, height: dotSize)
        cornerDot.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: dotSize, height: dotSize), transform: nil)
    }

    private func makeCheckmarkPath(in rect: CGRect) -> CGPath {
        let cx = rect.midX
        let cy = rect.midY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx - 5.5, y: cy - 0.5))
        path.addLine(to: CGPoint(x: cx - 1.5, y: cy - 4.5))
        path.addLine(to: CGPoint(x: cx + 6.0, y: cy + 4.5))
        return path
    }

    private func makeExclamationPath(in rect: CGRect) -> CGPath {
        let cx = rect.midX
        let cy = rect.midY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx, y: cy + 5.2))
        path.addLine(to: CGPoint(x: cx, y: cy - 1.2))
        path.move(to: CGPoint(x: cx, y: cy - 4.8))
        path.addLine(to: CGPoint(x: cx, y: cy - 5.1))
        return path
    }

    private func startSpinAnimation() {
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -Double.pi * 2
        spin.duration = 0.95
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        arcContainer.add(spin, forKey: "orbSpin")
    }

    private func startPulseAnimation() {
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.98
        scale.toValue = 1.18

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.65
        opacity.toValue = 0.0

        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 1.15
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        pulseRing.add(group, forKey: "orbPulse")
    }

    private func startWaveformAnimations() {
        let durations: [CFTimeInterval] = [0.46, 0.36, 0.52]
        let minScales: [CGFloat] = [0.45, 0.35, 0.45]
        let maxScales: [CGFloat] = [1.25, 1.15, 1.28]

        for (idx, bar) in waveBarLayers.enumerated() {
            let anim = CABasicAnimation(keyPath: "transform.scale.y")
            anim.fromValue = minScales[idx]
            anim.toValue = maxScales[idx]
            anim.duration = durations[idx]
            anim.autoreverses = true
            anim.repeatCount = .infinity
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            anim.timeOffset = Double(idx) * 0.14
            anim.isRemovedOnCompletion = false
            bar.add(anim, forKey: "waveScale")
        }
    }

    private func animateGlyphStroke() {
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = 0
        anim.toValue = 1
        anim.duration = 0.22
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        glyphLayer.strokeEnd = 1
        glyphLayer.add(anim, forKey: "checkDraw")
    }

    private func compactLabel(_ raw: String) -> String {
        let clean = raw.split(separator: "·").first.map(String.init) ?? raw
        return String(clean.prefix(2)).uppercased()
    }
}
