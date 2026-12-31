import AppKit
import QuartzCore

/// Ultra-slim, pure-vector obsidian waveform pill (`height = 32 pt`) designed to float
/// horizontally centered directly above Doubao's voice input bar.
/// 100% CoreGraphics / CAShapeLayer / CAGradientLayer geometry — zero raster assets.
@MainActor
public final class VectorWavePillView: NSView {
    public enum Mode: Equatable {
        case listening(label: String, compatible: Bool)
        case organizing(label: String, compatible: Bool)
        case translating(label: String)
        case success(label: String, latencyMs: Int?)
    }

    private let basePill = CAShapeLayer()
    private let topGloss = CAGradientLayer()
    private let topGlossMask = CAShapeLayer()
    private let rimGradient = CAGradientLayer()
    private let rimMask = CAShapeLayer()

    // Left pure-vector language capsule badge
    private let langPillLayer = CAShapeLayer()
    private let langLabel = NSTextField(labelWithString: "EN")

    // Right animated pure-vector elements
    private let waveBarCount = 11
    private let waveBars: [CAShapeLayer]
    private let shimmerTrack = CAShapeLayer()
    private let shimmerBeam = CAGradientLayer()
    private let shimmerMask = CAShapeLayer()
    private let statusLabel = NSTextField(labelWithString: "")
    private let checkGlyph = CAShapeLayer()

    private var currentMode: Mode?

    public override init(frame frameRect: NSRect) {
        self.waveBars = (0..<11).map { _ in CAShapeLayer() }
        super.init(frame: frameRect)
        setupLayers()
    }

    public required init?(coder: NSCoder) {
        self.waveBars = (0..<11).map { _ in CAShapeLayer() }
        super.init(coder: coder)
        setupLayers()
    }

    public override func layout() {
        super.layout()
        layoutVectorGeometry()
    }

    public static func preferredWidth(for mode: Mode) -> CGFloat {
        switch mode {
        case .listening:
            return 134
        case .organizing:
            return 112
        case .translating:
            return 112
        case .success(_, let ms):
            return ms != nil ? 112 : 104
        }
    }

    public func setMode(_ mode: Mode) {
        let changed = (currentMode != mode)
        currentMode = mode
        layoutVectorGeometry()

        if changed {
            stopAnimations()
        }

        switch mode {
        case .listening(let label, let compatible):
            setLanguageTag(label, accent: compatible
                ? NSColor(calibratedRed: 0.99, green: 0.76, blue: 0.24, alpha: 1)
                : NSColor(calibratedRed: 0.30, green: 0.80, blue: 1.0, alpha: 1))

            statusLabel.isHidden = true
            shimmerTrack.isHidden = true
            shimmerBeam.isHidden = true
            checkGlyph.isHidden = true

            let centerColor = NSColor.white
            let midColor = compatible
                ? NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.44, alpha: 0.96)
                : NSColor(calibratedRed: 0.72, green: 0.92, blue: 1.0, alpha: 0.96)
            let edgeColor = compatible
                ? NSColor(calibratedRed: 0.98, green: 0.62, blue: 0.16, alpha: 0.88)
                : NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.88)

            let midIdx = Double(waveBarCount - 1) / 2.0
            for (idx, bar) in waveBars.enumerated() {
                bar.isHidden = false
                let dist = abs(Double(idx) - midIdx)
                if dist <= 1.0 {
                    bar.fillColor = centerColor.cgColor
                } else if dist <= 3.0 {
                    bar.fillColor = midColor.cgColor
                } else {
                    bar.fillColor = edgeColor.cgColor
                }
            }

            rimGradient.colors = [
                (compatible ? edgeColor : NSColor(calibratedRed: 0.34, green: 0.82, blue: 1.0, alpha: 1)).withAlphaComponent(0.55).cgColor,
                NSColor.white.withAlphaComponent(0.14).cgColor,
                NSColor.white.withAlphaComponent(0.05).cgColor
            ]
            startWaveformAnimation()

        case .organizing(let label, let compatible):
            let accent = compatible
                ? NSColor(calibratedRed: 0.99, green: 0.76, blue: 0.24, alpha: 1)
                : NSColor(calibratedRed: 0.30, green: 0.80, blue: 1.0, alpha: 1)
            setLanguageTag(label, accent: accent)

            waveBars.forEach { $0.isHidden = true }
            checkGlyph.isHidden = true
            statusLabel.isHidden = false
            statusLabel.stringValue = "整理中"
            statusLabel.textColor = NSColor.white.withAlphaComponent(0.86)

            shimmerTrack.isHidden = false
            shimmerBeam.isHidden = false
            shimmerBeam.colors = [
                accent.withAlphaComponent(0.0).cgColor,
                accent.withAlphaComponent(0.95).cgColor,
                NSColor.white.cgColor,
                accent.withAlphaComponent(0.0).cgColor
            ]
            rimGradient.colors = [
                accent.withAlphaComponent(0.45).cgColor,
                NSColor.white.withAlphaComponent(0.12).cgColor,
                NSColor.white.withAlphaComponent(0.04).cgColor
            ]
            startShimmerAnimation()

        case .translating(let label):
            let ice = NSColor(calibratedRed: 0.30, green: 0.82, blue: 1.0, alpha: 1)
            setLanguageTag(label, accent: ice)

            waveBars.forEach { $0.isHidden = true }
            checkGlyph.isHidden = true
            statusLabel.isHidden = false
            statusLabel.stringValue = "翻译中"
            statusLabel.textColor = NSColor(calibratedRed: 0.78, green: 0.92, blue: 1.0, alpha: 0.95)

            shimmerTrack.isHidden = false
            shimmerBeam.isHidden = false
            shimmerBeam.colors = [
                ice.withAlphaComponent(0.0).cgColor,
                ice.withAlphaComponent(0.95).cgColor,
                NSColor.white.cgColor,
                ice.withAlphaComponent(0.0).cgColor
            ]
            rimGradient.colors = [
                ice.withAlphaComponent(0.60).cgColor,
                NSColor.white.withAlphaComponent(0.14).cgColor,
                NSColor.white.withAlphaComponent(0.05).cgColor
            ]
            startShimmerAnimation()

        case .success(let label, let latencyMs):
            let emerald = NSColor(calibratedRed: 0.20, green: 0.85, blue: 0.58, alpha: 1)
            setLanguageTag(label, accent: emerald)

            waveBars.forEach { $0.isHidden = true }
            shimmerTrack.isHidden = true
            shimmerBeam.isHidden = true

            checkGlyph.isHidden = false
            checkGlyph.strokeColor = NSColor(calibratedRed: 0.38, green: 0.96, blue: 0.70, alpha: 1).cgColor

            statusLabel.isHidden = false
            statusLabel.stringValue = latencyMs.map { "\($0)ms" } ?? "已替换"
            statusLabel.textColor = NSColor(calibratedRed: 0.62, green: 0.96, blue: 0.80, alpha: 0.95)

            rimGradient.colors = [
                emerald.withAlphaComponent(0.75).cgColor,
                emerald.withAlphaComponent(0.25).cgColor,
                NSColor.white.withAlphaComponent(0.06).cgColor
            ]
            animateCheckDraw()
        }
    }

    public func stopAnimations() {
        for bar in waveBars {
            bar.removeAllAnimations()
        }
        shimmerBeam.removeAllAnimations()
        checkGlyph.removeAllAnimations()
    }

    // MARK: - Setup & Pure Vector Geometry

    private func setupLayers() {
        wantsLayer = true
        guard let root = layer else { return }

        // Deep obsidian capsule body — crisp on both white WeChat & dark windows
        basePill.fillColor = NSColor(calibratedRed: 0.058, green: 0.062, blue: 0.078, alpha: 0.95).cgColor
        root.addSublayer(basePill)

        // Subtle top specular glass sheen
        topGloss.colors = [
            NSColor.white.withAlphaComponent(0.12).cgColor,
            NSColor.white.withAlphaComponent(0.0).cgColor
        ]
        topGloss.startPoint = CGPoint(x: 0.5, y: 0.0)
        topGloss.endPoint = CGPoint(x: 0.5, y: 0.65)
        topGloss.mask = topGlossMask
        root.addSublayer(topGloss)

        // Precision 1pt specular rim border
        rimMask.fillColor = NSColor.clear.cgColor
        rimMask.strokeColor = NSColor.white.cgColor
        rimMask.lineWidth = 1.0
        rimGradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        rimGradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        rimGradient.mask = rimMask
        root.addSublayer(rimGradient)

        // Left language mini pill
        langPillLayer.fillColor = NSColor.white.withAlphaComponent(0.10).cgColor
        root.addSublayer(langPillLayer)

        langLabel.alignment = .center
        langLabel.isBordered = false
        langLabel.drawsBackground = false
        langLabel.isEditable = false
        langLabel.lineBreakMode = .byClipping
        langLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(langLabel)

        // Symmetric pure-vector waveform bars
        for bar in waveBars {
            bar.isHidden = true
            root.addSublayer(bar)
        }

        // Sleek horizontal shimmer progress line (for organizing / translating)
        shimmerTrack.fillColor = NSColor.white.withAlphaComponent(0.12).cgColor
        shimmerTrack.isHidden = true
        root.addSublayer(shimmerTrack)

        shimmerBeam.startPoint = CGPoint(x: 0, y: 0.5)
        shimmerBeam.endPoint = CGPoint(x: 1, y: 0.5)
        shimmerBeam.mask = shimmerMask
        shimmerBeam.isHidden = true
        root.addSublayer(shimmerBeam)

        // Pure-vector checkmark
        checkGlyph.fillColor = NSColor.clear.cgColor
        checkGlyph.lineWidth = 1.85
        checkGlyph.lineCap = .round
        checkGlyph.lineJoin = .round
        checkGlyph.isHidden = true
        root.addSublayer(checkGlyph)

        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statusLabel.alignment = .left
        statusLabel.isBordered = false
        statusLabel.drawsBackground = false
        statusLabel.isEditable = false
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(statusLabel)

        NSLayoutConstraint.activate([
            langLabel.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 23),
            langLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            statusLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 56),
            statusLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 0.5)
        ])
    }

    private func layoutVectorGeometry() {
        let rect = bounds
        guard rect.width > 0, rect.height > 0 else { return }

        let radius = rect.height / 2
        let pillPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        basePill.frame = rect
        basePill.path = pillPath

        topGloss.frame = rect
        topGlossMask.frame = rect
        topGlossMask.path = pillPath

        let rimRect = rect.insetBy(dx: 0.55, dy: 0.55)
        let rimRadius = max(1, rimRect.height / 2)
        rimGradient.frame = rect
        rimMask.frame = rect
        rimMask.path = CGPath(roundedRect: rimRect, cornerWidth: rimRadius, cornerHeight: rimRadius, transform: nil)

        // Left language pill (`28 x 18 pt`, centered horizontally at x = 23)
        let badgeRect = CGRect(x: 9, y: rect.midY - 9, width: 28, height: 18)
        langPillLayer.frame = rect
        langPillLayer.path = CGPath(roundedRect: badgeRect, cornerWidth: 9, cornerHeight: 9, transform: nil)

        // Right 11-bar symmetric acoustic waveform (graceful bell envelope like Doubao / Wispr)
        let waveRegionStart: CGFloat = 48
        let waveRegionEnd: CGFloat = rect.width - 14
        let availW = max(40, waveRegionEnd - waveRegionStart)
        let barW: CGFloat = 1.9
        let step = (availW - barW) / CGFloat(max(1, waveBarCount - 1))
        let envelope: [CGFloat] = [4.0, 6.2, 9.2, 12.2, 14.8, 16.0, 14.8, 12.2, 9.2, 6.2, 4.0]

        for (idx, bar) in waveBars.enumerated() {
            let h = envelope[idx]
            let x = waveRegionStart + CGFloat(idx) * step
            bar.bounds = CGRect(x: 0, y: 0, width: barW, height: h)
            bar.position = CGPoint(x: x + barW / 2, y: rect.midY)
            bar.path = CGPath(roundedRect: bar.bounds, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        }

        // Sleek horizontal shimmer track neatly centered under the status label
        let trackRect = CGRect(x: 50, y: 4.5, width: max(20, rect.width - 64), height: 1.8)
        let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 0.9, cornerHeight: 0.9, transform: nil)
        shimmerTrack.frame = rect
        shimmerTrack.path = trackPath

        shimmerBeam.frame = rect
        shimmerMask.frame = rect
        shimmerMask.path = trackPath

        // Crisp vector checkmark positioned neatly before status text
        let cx: CGFloat = 48.0
        let cy: CGFloat = rect.midY
        let checkPath = CGMutablePath()
        checkPath.move(to: CGPoint(x: cx - 3.6, y: cy - 0.3))
        checkPath.addLine(to: CGPoint(x: cx - 1.0, y: cy - 3.1))
        checkPath.addLine(to: CGPoint(x: cx + 4.0, y: cy + 3.2))
        checkGlyph.frame = rect
        checkGlyph.path = checkPath
    }

    private func setLanguageTag(_ raw: String, accent: NSColor) {
        let clean = raw.split(separator: "·").first.map(String.init) ?? raw
        let text = String(clean.prefix(2)).uppercased()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
            .foregroundColor: accent,
            .kern: 0.4,
            .paragraphStyle: paragraph
        ]
        langLabel.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
        langLabel.sizeToFit()
        langPillLayer.fillColor = accent.withAlphaComponent(0.16).cgColor
    }

    private func startWaveformAnimation() {
        let durations: [CFTimeInterval] = [0.58, 0.48, 0.42, 0.36, 0.34, 0.32, 0.36, 0.40, 0.46, 0.52, 0.60]
        let minScales: [CGFloat] = [0.50, 0.44, 0.38, 0.34, 0.32, 0.30, 0.32, 0.34, 0.38, 0.44, 0.50]
        let maxScales: [CGFloat] = [1.22, 1.18, 1.15, 1.12, 1.10, 1.08, 1.10, 1.12, 1.15, 1.18, 1.22]

        for (idx, bar) in waveBars.enumerated() {
            let anim = CABasicAnimation(keyPath: "transform.scale.y")
            anim.fromValue = minScales[idx]
            anim.toValue = maxScales[idx]
            anim.duration = durations[idx]
            anim.autoreverses = true
            anim.repeatCount = .infinity
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            anim.timeOffset = Double(idx) * 0.08
            anim.isRemovedOnCompletion = false
            bar.add(anim, forKey: "wave")
        }
    }

    private func startShimmerAnimation() {
        let anim = CABasicAnimation(keyPath: "locations")
        anim.fromValue = [-0.6, -0.3, -0.1, 0.1]
        anim.toValue = [0.9, 1.1, 1.3, 1.6]
        anim.duration = 1.15
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        anim.isRemovedOnCompletion = false
        shimmerBeam.add(anim, forKey: "shimmer")
    }

    private func animateCheckDraw() {
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = 0
        anim.toValue = 1
        anim.duration = 0.22
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        checkGlyph.strokeEnd = 1
        checkGlyph.add(anim, forKey: "check")
    }
}
