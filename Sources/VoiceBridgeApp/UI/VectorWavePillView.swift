import AppKit
import QuartzCore

/// Ultra-slim, pure-vector waveform pill (`height = 32 pt`) styled with Doubao Input Method's
/// native adaptive macOS palette:
/// - Light Mode: crisp white frosted pill (#FFFFFF) + Doubao Blue (#4F84FF) waveform & badge (#CAE4FF48)
/// - Dark Mode: sleek graphite pill (#242528) + Doubao Dark Blue (#5B8CFF) waveform & badge
/// 100% CoreGraphics / CAShapeLayer / CAGradientLayer vector geometry — zero raster assets.
@MainActor
public final class VectorWavePillView: NSView {
    public enum Mode: Equatable {
        case listening(label: String, compatible: Bool)
        case organizing(label: String, compatible: Bool)
        case translating(label: String)
        case success(label: String, latencyMs: Int?)
    }

    private let basePill = CAShapeLayer()
    private let rimStroke = CAShapeLayer()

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

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if let mode = currentMode {
            applyModeStyling(mode, restartAnimations: false)
        }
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
        applyModeStyling(mode, restartAnimations: changed)
    }

    public func stopAnimations() {
        for bar in waveBars {
            bar.removeAllAnimations()
        }
        shimmerBeam.removeAllAnimations()
        checkGlyph.removeAllAnimations()
    }

    // MARK: - Doubao Adaptive Theme Resolution

    private var isDarkAppearance: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var doubaoBlue: NSColor {
        isDarkAppearance
            ? NSColor(calibratedRed: 0.357, green: 0.549, blue: 1.0, alpha: 1.0) // #5B8CFF
            : NSColor(calibratedRed: 0.310, green: 0.518, blue: 1.0, alpha: 1.0) // #4F84FF
    }

    private var doubaoBlueSoftFill: NSColor {
        isDarkAppearance
            ? NSColor(calibratedRed: 0.357, green: 0.549, blue: 1.0, alpha: 0.20)
            : NSColor(calibratedRed: 0.792, green: 0.894, blue: 1.0, alpha: 0.52) // #CAE4FF
    }

    private var pillFillColor: NSColor {
        isDarkAppearance
            ? NSColor(calibratedRed: 0.145, green: 0.149, blue: 0.161, alpha: 0.96) // #252629
            : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.97)     // #FFFFFF
    }

    private var pillBorderColor: NSColor {
        isDarkAppearance
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.08)
    }

    private var primaryTextColor: NSColor {
        isDarkAppearance
            ? NSColor.white.withAlphaComponent(0.92)
            : NSColor(calibratedRed: 0.063, green: 0.094, blue: 0.157, alpha: 1.0) // #101828
    }

    private var emeraldColor: NSColor {
        isDarkAppearance
            ? NSColor(calibratedRed: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
            : NSColor(calibratedRed: 0.063, green: 0.686, blue: 0.459, alpha: 1.0)
    }

    private func applyModeStyling(_ mode: Mode, restartAnimations: Bool) {
        if restartAnimations {
            stopAnimations()
        }

        basePill.fillColor = pillFillColor.cgColor

        switch mode {
        case .listening(let label, _):
            setLanguageTag(label, textColor: doubaoBlue, fillColor: doubaoBlueSoftFill)

            statusLabel.isHidden = true
            shimmerTrack.isHidden = true
            shimmerBeam.isHidden = true
            checkGlyph.isHidden = true

            // Pure native Doubao blue acoustic waveform (rich center -> soft airy edges)
            let midIdx = Double(waveBarCount - 1) / 2.0
            for (idx, bar) in waveBars.enumerated() {
                bar.isHidden = false
                let dist = abs(Double(idx) - midIdx)
                let alpha: CGFloat = dist <= 1.2 ? 1.0 : (dist <= 3.2 ? 0.78 : 0.48)
                bar.fillColor = doubaoBlue.withAlphaComponent(alpha).cgColor
            }

            rimStroke.strokeColor = pillBorderColor.cgColor
            if restartAnimations {
                startWaveformAnimation()
            }

        case .organizing(let label, _):
            setLanguageTag(label, textColor: doubaoBlue, fillColor: doubaoBlueSoftFill)

            waveBars.forEach { $0.isHidden = true }
            checkGlyph.isHidden = true
            statusLabel.isHidden = false
            statusLabel.stringValue = "整理中"
            statusLabel.textColor = primaryTextColor

            shimmerTrack.isHidden = false
            shimmerTrack.fillColor = doubaoBlue.withAlphaComponent(isDarkAppearance ? 0.22 : 0.16).cgColor
            shimmerBeam.isHidden = false
            shimmerBeam.colors = [
                doubaoBlue.withAlphaComponent(0.0).cgColor,
                doubaoBlue.withAlphaComponent(0.85).cgColor,
                doubaoBlue.cgColor,
                doubaoBlue.withAlphaComponent(0.0).cgColor
            ]
            rimStroke.strokeColor = pillBorderColor.cgColor
            if restartAnimations {
                startShimmerAnimation()
            }

        case .translating(let label):
            setLanguageTag(label, textColor: doubaoBlue, fillColor: doubaoBlueSoftFill)

            waveBars.forEach { $0.isHidden = true }
            checkGlyph.isHidden = true
            statusLabel.isHidden = false
            statusLabel.stringValue = "翻译中"
            statusLabel.textColor = doubaoBlue

            shimmerTrack.isHidden = false
            shimmerTrack.fillColor = doubaoBlue.withAlphaComponent(isDarkAppearance ? 0.24 : 0.16).cgColor
            shimmerBeam.isHidden = false
            shimmerBeam.colors = [
                doubaoBlue.withAlphaComponent(0.0).cgColor,
                doubaoBlue.withAlphaComponent(0.95).cgColor,
                doubaoBlue.cgColor,
                doubaoBlue.withAlphaComponent(0.0).cgColor
            ]
            rimStroke.strokeColor = doubaoBlue.withAlphaComponent(isDarkAppearance ? 0.45 : 0.30).cgColor
            if restartAnimations {
                startShimmerAnimation()
            }

        case .success(let label, let latencyMs):
            let greenFill = emeraldColor.withAlphaComponent(isDarkAppearance ? 0.20 : 0.14)
            setLanguageTag(label, textColor: emeraldColor, fillColor: greenFill)

            waveBars.forEach { $0.isHidden = true }
            shimmerTrack.isHidden = true
            shimmerBeam.isHidden = true

            checkGlyph.isHidden = false
            checkGlyph.strokeColor = emeraldColor.cgColor

            statusLabel.isHidden = false
            statusLabel.stringValue = latencyMs.map { "\($0)ms" } ?? "已替换"
            statusLabel.textColor = emeraldColor

            rimStroke.strokeColor = emeraldColor.withAlphaComponent(isDarkAppearance ? 0.45 : 0.35).cgColor
            if restartAnimations {
                animateCheckDraw()
            }
        }
    }

    // MARK: - Setup & Pure Vector Geometry

    private func setupLayers() {
        wantsLayer = true
        guard let root = layer else { return }

        root.addSublayer(basePill)

        rimStroke.fillColor = NSColor.clear.cgColor
        rimStroke.lineWidth = 0.9
        root.addSublayer(rimStroke)

        root.addSublayer(langPillLayer)

        langLabel.alignment = .center
        langLabel.isBordered = false
        langLabel.drawsBackground = false
        langLabel.isEditable = false
        langLabel.lineBreakMode = .byClipping
        langLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(langLabel)

        for bar in waveBars {
            bar.isHidden = true
            root.addSublayer(bar)
        }

        shimmerTrack.isHidden = true
        root.addSublayer(shimmerTrack)

        shimmerBeam.startPoint = CGPoint(x: 0, y: 0.5)
        shimmerBeam.endPoint = CGPoint(x: 1, y: 0.5)
        shimmerBeam.mask = shimmerMask
        shimmerBeam.isHidden = true
        root.addSublayer(shimmerBeam)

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

        let rimRect = rect.insetBy(dx: 0.5, dy: 0.5)
        let rimRadius = max(1, rimRect.height / 2)
        rimStroke.frame = rect
        rimStroke.path = CGPath(roundedRect: rimRect, cornerWidth: rimRadius, cornerHeight: rimRadius, transform: nil)

        // Left language pill (`28 x 18 pt`, centered horizontally at x = 23)
        let badgeRect = CGRect(x: 9, y: rect.midY - 9, width: 28, height: 18)
        langPillLayer.frame = rect
        langPillLayer.path = CGPath(roundedRect: badgeRect, cornerWidth: 9, cornerHeight: 9, transform: nil)

        // Right 11-bar symmetric acoustic waveform matching Doubao's fluid blue waveform aesthetic
        let waveRegionStart: CGFloat = 48
        let waveRegionEnd: CGFloat = rect.width - 14
        let availW = max(40, waveRegionEnd - waveRegionStart)
        let barW: CGFloat = 2.0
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
        let trackRect = CGRect(x: 50, y: 4.5, width: max(20, rect.width - 64), height: 1.9)
        let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 0.95, cornerHeight: 0.95, transform: nil)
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

    private func setLanguageTag(_ raw: String, textColor: NSColor, fillColor: NSColor) {
        let clean = raw.split(separator: "·").first.map(String.init) ?? raw
        let text = String(clean.prefix(2)).uppercased()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
            .foregroundColor: textColor,
            .kern: 0.4,
            .paragraphStyle: paragraph
        ]
        langLabel.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
        langLabel.sizeToFit()
        langPillLayer.fillColor = fillColor.cgColor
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
