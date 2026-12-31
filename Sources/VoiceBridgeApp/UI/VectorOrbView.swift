import AppKit
import QuartzCore

/// Precision obsidian-glass pure-vector circular orb (`40 x 40 pt`).
/// 100% CoreGraphics / CAShapeLayer / CAGradientLayer vector geometry — zero raster assets,
/// sharp at every Retina scale, designed to sit seamlessly beside Doubao's voice input bar.
@MainActor
public final class VectorOrbView: NSView {
    public enum Mode: Equatable {
        case listening(label: String, compatibleWarning: Bool)
        case working(label: String, compatibleWarning: Bool)
        case success
        case warning
        case error
    }

    private let baseDisc = CAShapeLayer()
    private let innerGloss = CAGradientLayer()
    private let innerGlossMask = CAShapeLayer()
    private let outerRimGradient = CAGradientLayer()
    private let outerRimMask = CAShapeLayer()

    private let trackRing = CAShapeLayer()
    private let arcContainer = CALayer()
    private let arcGradient = CAGradientLayer()
    private let arcMask = CAShapeLayer()
    private let pulseRing = CAShapeLayer()
    private let glyphLayer = CAShapeLayer()
    private let waveBarLayers: [CAShapeLayer] = (0..<5).map { _ in CAShapeLayer() }
    private let centerLabel = NSTextField(labelWithString: "")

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

            // Pure white/ice-cyan bars for direct AX, warm amber-gold for WeChat compatible mode
            let primaryColor = isCompatible
                ? NSColor(calibratedRed: 0.99, green: 0.78, blue: 0.28, alpha: 1)
                : NSColor(calibratedRed: 0.86, green: 0.95, blue: 1.0, alpha: 1)
            let accentColor = isCompatible
                ? NSColor(calibratedRed: 0.98, green: 0.62, blue: 0.16, alpha: 1)
                : NSColor(calibratedRed: 0.22, green: 0.76, blue: 0.98, alpha: 1)

            for (idx, bar) in waveBarLayers.enumerated() {
                bar.isHidden = false
                bar.fillColor = (idx == 2 ? NSColor.white : (idx == 1 || idx == 3 ? primaryColor : accentColor)).cgColor
            }

            trackRing.strokeColor = NSColor.white.withAlphaComponent(0.08).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                accentColor.withAlphaComponent(0.88).cgColor,
                primaryColor.withAlphaComponent(0.45).cgColor,
                accentColor.withAlphaComponent(0.22).cgColor
            ]
            arcContainer.isHidden = false

            pulseRing.isHidden = false
            pulseRing.strokeColor = accentColor.withAlphaComponent(0.55).cgColor
            startPulseAnimation()
            startWaveformAnimations()

        case .working(let label, let isCompatible):
            waveBarLayers.forEach { $0.isHidden = true }
            glyphLayer.isHidden = true
            pulseRing.isHidden = true

            let text = compactLabel(label)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.95),
                .kern: 0.8
            ]
            centerLabel.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
            centerLabel.isHidden = false

            let headColor = isCompatible
                ? NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.36, alpha: 1)
                : NSColor(calibratedRed: 0.92, green: 0.98, blue: 1.0, alpha: 1)
            let tailColor = isCompatible
                ? NSColor(calibratedRed: 0.98, green: 0.64, blue: 0.14, alpha: 0.95)
                : NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.95)

            trackRing.strokeColor = NSColor.white.withAlphaComponent(0.09).cgColor
            arcMask.strokeStart = 0.06
            arcMask.strokeEnd = 0.76
            arcGradient.colors = [
                headColor.cgColor,
                tailColor.cgColor,
                tailColor.withAlphaComponent(0.04).cgColor
            ]
            arcContainer.isHidden = false
            startSpinAnimation()

        case .success:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true

            let emerald = NSColor(calibratedRed: 0.20, green: 0.85, blue: 0.58, alpha: 1)
            trackRing.strokeColor = emerald.withAlphaComponent(0.18).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [
                emerald.cgColor,
                NSColor(calibratedRed: 0.45, green: 0.96, blue: 0.74, alpha: 1).cgColor,
                emerald.withAlphaComponent(0.45).cgColor
            ]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = NSColor(calibratedRed: 0.38, green: 0.95, blue: 0.70, alpha: 1).cgColor
            glyphLayer.path = makeCheckmarkPath(in: bounds)
            animateGlyphStroke()

        case .warning:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true

            let amber = NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.18, alpha: 1)
            trackRing.strokeColor = amber.withAlphaComponent(0.20).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [amber.cgColor, amber.withAlphaComponent(0.35).cgColor]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = amber.cgColor
            glyphLayer.path = makeExclamationPath(in: bounds)
            glyphLayer.strokeEnd = 1.0

        case .error:
            waveBarLayers.forEach { $0.isHidden = true }
            centerLabel.isHidden = true
            pulseRing.isHidden = true

            let coral = NSColor(calibratedRed: 0.98, green: 0.44, blue: 0.52, alpha: 1)
            trackRing.strokeColor = coral.withAlphaComponent(0.20).cgColor
            arcMask.strokeStart = 0
            arcMask.strokeEnd = 1.0
            arcGradient.colors = [coral.cgColor, coral.withAlphaComponent(0.35).cgColor]
            arcContainer.isHidden = false

            glyphLayer.isHidden = false
            glyphLayer.strokeColor = coral.cgColor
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

    // MARK: - Pure Vector Setup

    private func setupLayers() {
        wantsLayer = true
        guard let root = layer else { return }

        // Deep obsidian sphere disc (looks sharp on both white WeChat and dark wallpapers)
        baseDisc.fillColor = NSColor(calibratedRed: 0.055, green: 0.059, blue: 0.075, alpha: 0.95).cgColor
        root.addSublayer(baseDisc)

        // Subtle top specular sheen inside the sphere
        innerGloss.type = .radial
        innerGloss.colors = [
            NSColor.white.withAlphaComponent(0.14).cgColor,
            NSColor.white.withAlphaComponent(0.0).cgColor
        ]
        innerGloss.startPoint = CGPoint(x: 0.5, y: 0.10)
        innerGloss.endPoint = CGPoint(x: 0.5, y: 0.85)
        innerGloss.mask = innerGlossMask
        root.addSublayer(innerGloss)

        // Precision metallic hairline outer rim
        outerRimMask.fillColor = NSColor.clear.cgColor
        outerRimMask.strokeColor = NSColor.white.cgColor
        outerRimMask.lineWidth = 1.0
        outerRimGradient.colors = [
            NSColor.white.withAlphaComponent(0.30).cgColor,
            NSColor.white.withAlphaComponent(0.08).cgColor,
            NSColor.white.withAlphaComponent(0.04).cgColor
        ]
        outerRimGradient.startPoint = CGPoint(x: 0.2, y: 0.0)
        outerRimGradient.endPoint = CGPoint(x: 0.8, y: 1.0)
        outerRimGradient.mask = outerRimMask
        root.addSublayer(outerRimGradient)

        pulseRing.fillColor = NSColor.clear.cgColor
        pulseRing.lineWidth = 1.2
        pulseRing.isHidden = true
        root.addSublayer(pulseRing)

        trackRing.fillColor = NSColor.clear.cgColor
        trackRing.lineWidth = 1.6
        root.addSublayer(trackRing)

        arcMask.fillColor = NSColor.clear.cgColor
        arcMask.strokeColor = NSColor.white.cgColor
        arcMask.lineWidth = 1.85
        arcMask.lineCap = .round

        arcGradient.startPoint = CGPoint(x: 0, y: 0)
        arcGradient.endPoint = CGPoint(x: 1, y: 1)
        arcGradient.mask = arcMask
        arcContainer.addSublayer(arcGradient)
        root.addSublayer(arcContainer)

        glyphLayer.fillColor = NSColor.clear.cgColor
        glyphLayer.lineWidth = 2.0
        glyphLayer.lineCap = .round
        glyphLayer.lineJoin = .round
        glyphLayer.isHidden = true
        root.addSublayer(glyphLayer)

        for bar in waveBarLayers {
            bar.isHidden = true
            root.addSublayer(bar)
        }

        centerLabel.alignment = .center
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
        let fullDiameter = min(rect.width, rect.height)
        let discRect = CGRect(
            x: center.x - fullDiameter / 2,
            y: center.y - fullDiameter / 2,
            width: fullDiameter,
            height: fullDiameter
        )
        let discPath = CGPath(ellipseIn: discRect, transform: nil)
        baseDisc.frame = rect
        baseDisc.path = discPath

        innerGloss.frame = rect
        innerGlossMask.frame = rect
        innerGlossMask.path = discPath

        let rimPath = CGPath(ellipseIn: discRect.insetBy(dx: 0.6, dy: 0.6), transform: nil)
        outerRimGradient.frame = rect
        outerRimMask.frame = rect
        outerRimMask.path = rimPath

        let ringRadius = fullDiameter / 2 - 4.2
        let ringPath = CGPath(
            ellipseIn: CGRect(x: center.x - ringRadius, y: center.y - ringRadius, width: ringRadius * 2, height: ringRadius * 2),
            transform: nil
        )

        trackRing.frame = rect
        trackRing.path = ringPath

        pulseRing.frame = rect
        pulseRing.path = ringPath

        arcContainer.frame = rect
        arcGradient.frame = rect
        arcMask.frame = rect
        arcMask.path = ringPath

        glyphLayer.frame = rect
        if let mode = currentMode {
            switch mode {
            case .success:
                glyphLayer.path = makeCheckmarkPath(in: rect)
            case .warning, .error:
                glyphLayer.path = makeExclamationPath(in: rect)
            default:
                break
            }
        }

        // 5 refined symmetric vector waveform bars (diamond profile like Wispr / Doubao)
        let barW: CGFloat = 1.85
        let barSpacing: CGFloat = 2.1
        let totalW = barW * 5 + barSpacing * 4
        let startX = center.x - totalW / 2
        let baseHeights: [CGFloat] = [5.0, 10.5, 14.5, 10.5, 5.0]
        for (idx, bar) in waveBarLayers.enumerated() {
            let h = baseHeights[idx]
            let x = startX + CGFloat(idx) * (barW + barSpacing)
            bar.bounds = CGRect(x: 0, y: 0, width: barW, height: h)
            bar.position = CGPoint(x: x + barW / 2, y: center.y)
            bar.path = CGPath(roundedRect: bar.bounds, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        }
    }

    private func makeCheckmarkPath(in rect: CGRect) -> CGPath {
        let cx = rect.midX
        let cy = rect.midY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx - 5.2, y: cy - 0.4))
        path.addLine(to: CGPoint(x: cx - 1.4, y: cy - 4.2))
        path.addLine(to: CGPoint(x: cx + 5.8, y: cy + 4.2))
        return path
    }

    private func makeExclamationPath(in rect: CGRect) -> CGPath {
        let cx = rect.midX
        let cy = rect.midY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx, y: cy + 5.0))
        path.addLine(to: CGPoint(x: cx, y: cy - 1.0))
        path.move(to: CGPoint(x: cx, y: cy - 4.5))
        path.addLine(to: CGPoint(x: cx, y: cy - 4.9))
        return path
    }

    private func startSpinAnimation() {
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -Double.pi * 2
        spin.duration = 0.88
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        arcContainer.add(spin, forKey: "orbSpin")
    }

    private func startPulseAnimation() {
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.96
        scale.toValue = 1.15

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.55
        opacity.toValue = 0.0

        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 1.25
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        pulseRing.add(group, forKey: "orbPulse")
    }

    private func startWaveformAnimations() {
        let durations: [CFTimeInterval] = [0.54, 0.42, 0.36, 0.46, 0.58]
        let minScales: [CGFloat] = [0.45, 0.38, 0.34, 0.38, 0.45]
        let maxScales: [CGFloat] = [1.25, 1.18, 1.12, 1.18, 1.25]

        for (idx, bar) in waveBarLayers.enumerated() {
            let anim = CABasicAnimation(keyPath: "transform.scale.y")
            anim.fromValue = minScales[idx]
            anim.toValue = maxScales[idx]
            anim.duration = durations[idx]
            anim.autoreverses = true
            anim.repeatCount = .infinity
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            anim.timeOffset = Double(idx) * 0.11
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
