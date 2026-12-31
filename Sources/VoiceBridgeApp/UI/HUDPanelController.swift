import AppKit
import CoreGraphics
import QuartzCore
import VoiceBridgeCore

public enum PassiveHUDActionMode: Equatable {
    case none
    case translateNow
    case retry(sourceText: String)
    case rescueInput
    case copyResult(translatedText: String)
}

public enum PassiveHUDTone: Equatable {
    case neutral
    case working
    case success
    case warning
    case error
}

private enum HUDVisualForm {
    case orb
    case compactPill
    case expandedCard
}

private final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class CaptureTextView: NSTextView {
    var onEscapeKey: (() -> Void)?

    override func cancelOperation(_ sender: Any?) {
        onEscapeKey?()
    }
}

@MainActor
public final class HUDPanelController: NSObject, NSTextViewDelegate {
    public var onTextCommittedChange: ((String) -> Void)?
    public var onCancelRequested: (() -> Void)?
    public var onCopySourceRequested: ((String) -> Void)?
    public var onOpenSettingsRequested: (() -> Void)?
    public var onPrimaryActionRequested: ((PassiveHUDActionMode) -> Void)?

    private static let orbDiameter: CGFloat = 40
    private static let compactPillHeight: CGFloat = 40
    private static let compactMinWidth: CGFloat = 192
    private static let compactMaxWidth: CGFloat = 440
    private static let expandedCardWidth: CGFloat = 480
    private static let expandedCardHeight: CGFloat = 116

    private var panel: CapturePanel?
    private var visualEffect: NSVisualEffectView!
    private var accentStrip: NSView!
    private var accentGradient: CAGradientLayer!
    private var orbView: VectorOrbView!
    private var topRow: NSStackView!
    private var divider: NSBox!
    private var scrollView: NSScrollView!

    private var waveformView: LiveWaveformView!
    private var statusBadgeLabel: NSTextField!
    private var statusMessageLabel: NSTextField!
    private var hintBadge: NSTextField!
    private var spinner: NSProgressIndicator!
    private var textView: CaptureTextView!
    private var placeholderLabel: NSTextField!
    private var primaryActionButton: NSButton!
    private var copyButton: NSButton!
    private var settingsButton: NSButton!

    private var topRowLeadingConstraint: NSLayoutConstraint!
    private var topRowTopConstraint: NSLayoutConstraint!

    private var lastErrorSourceText: String?
    private var activePassiveMode: PassiveHUDActionMode = .none
    private var autoHideWorkItem: DispatchWorkItem?
    private var anchorRecheckItems: [DispatchWorkItem] = []
    private var currentForm: HUDVisualForm = .orb
    private var lastDoubaoBarFrame: NSRect?
    private var lastDoubaoBarSeenAt: Date?

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public var currentPassiveActionMode: PassiveHUDActionMode {
        activePassiveMode
    }

    public var isActionableForReturn: Bool {
        guard isVisible else { return false }
        switch activePassiveMode {
        case .none: return false
        case .translateNow, .retry, .rescueInput, .copyResult: return true
        }
    }

    public func triggerPrimaryAction() {
        guard activePassiveMode != .none else { return }
        onPrimaryActionRequested?(activePassiveMode)
    }

    /// Manual relay capsule mode (explicitly opened from menu bar or manual-in-HUD trigger mode).
    public func showAndFocus(preset: TranslationPreset, state: BridgeState) {
        cancelPendingTimers()
        ensurePanel()
        guard let panel else { return }

        activePassiveMode = .none
        primaryActionButton.isHidden = true
        textView.string = ""
        placeholderLabel.isHidden = false
        lastErrorSourceText = nil

        applyVisualForm(.expandedCard, targetWidth: Self.expandedCardWidth, animated: false)
        positionPanelNearDoubaoOrScreen(panel, form: .expandedCard, preferCenterBottom: true)
        update(preset: preset, state: state)

        panel.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    /// Shows a minimalist pure-vector circular orb (`38 x 38 pt`) anchored right next to Doubao's
    /// voice input bar for all normal voice-translation states (listening / organizing / translating / done).
    /// Smoothly expands into a compact pill ONLY on actionable errors/rescue, or a card for read-only selection results.
    public func showPassiveBanner(
        preset: TranslationPreset,
        status: String,
        expandedBodyText: String? = nil,
        captureIndicatorWarning: Bool? = nil,
        tone: PassiveHUDTone = .neutral,
        showWaveform: Bool,
        isSpinning: Bool,
        actionMode: PassiveHUDActionMode = .none,
        autoHideAfterSeconds: Double? = nil
    ) {
        cancelPendingTimers()
        ensurePanel()
        guard let panel else { return }

        let wasVisible = panel.isVisible
        activePassiveMode = actionMode

        let bodyText = expandedBodyText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let needsPillForAlert = (tone == .error) || (tone == .warning && !isSpinning)

        let targetForm: HUDVisualForm
        if !bodyText.isEmpty {
            targetForm = .expandedCard
        } else if needsPillForAlert {
            targetForm = .compactPill
        } else {
            targetForm = .orb
        }

        // Update pure-vector orb mode
        let isCompatible = captureIndicatorWarning ?? false
        switch tone {
        case .success:
            orbView.setMode(.success)
        case .error:
            orbView.setMode(.error)
        case .warning where !isSpinning:
            orbView.setMode(.warning)
        default:
            if showWaveform {
                orbView.setMode(.listening(label: preset.shortLabel, compatibleWarning: isCompatible))
            } else {
                orbView.setMode(.working(label: preset.shortLabel, compatibleWarning: isCompatible))
            }
        }

        // Update pill / card subviews when expanded beyond pure orb
        statusBadgeLabel.stringValue = " \(preset.shortLabel) "
        statusMessageLabel.stringValue = status
        statusMessageLabel.textColor = color(for: tone)
        configureActionButtons(mode: actionMode, isError: tone == .error)
        waveformView.isHidden = true
        spinner.stopAnimation(nil)
        spinner.isHidden = true

        switch targetForm {
        case .orb:
            textView.isEditable = false
            textView.string = ""
            placeholderLabel.isHidden = true
            applyVisualForm(.orb, targetWidth: Self.orbDiameter, animated: wasVisible)

        case .compactPill:
            textView.isEditable = false
            textView.string = ""
            placeholderLabel.isHidden = true
            let idealWidth = computeCompactPillWidth()
            applyVisualForm(.compactPill, targetWidth: idealWidth, animated: wasVisible)

        case .expandedCard:
            textView.isEditable = false
            textView.string = bodyText
            placeholderLabel.isHidden = true
            applyVisualForm(.expandedCard, targetWidth: Self.expandedCardWidth, animated: wasVisible)
        }

        positionPanelNearDoubaoOrScreen(panel, form: targetForm, preferCenterBottom: false)

        if !wasVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
            // Doubao's voice bar often appears ~100-250ms after hotkey down; re-anchor smoothly once visible.
            scheduleDoubaoAnchorRecheck(for: targetForm)
        } else {
            panel.orderFrontRegardless()
        }

        if let delay = autoHideAfterSeconds {
            let item = DispatchWorkItem { [weak self] in
                self?.fadeOutAndHide()
            }
            autoHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    public func update(preset: TranslationPreset, state: BridgeState) {
        guard panel != nil else { return }

        statusBadgeLabel.stringValue = " \(preset.shortLabel) "
        primaryActionButton.isHidden = true
        copyButton.isHidden = true
        settingsButton.isHidden = true
        lastErrorSourceText = nil
        activePassiveMode = .none

        switch state {
        case .idle:
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            waveformView.isHidden = true
            waveformView.setAnimating(false, color: .systemCyan)

        case .listening(_, let autoTrigger, _):
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            waveformView.isHidden = false
            waveformView.setAnimating(true, color: NSColor(calibratedRed: 0.34, green: 0.85, blue: 1.0, alpha: 1))
            statusMessageLabel.textColor = .labelColor
            if autoTrigger {
                statusMessageLabel.stringValue = "聆听中 · 松手自动翻译"
                placeholderLabel.stringValue = "豆包识别的文字将在此中转…"
            } else {
                statusMessageLabel.stringValue = "请按豆包键说话"
                placeholderLabel.stringValue = "按住豆包语音键开始说话…"
            }
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false
            textView.isEditable = true

        case .capturing:
            waveformView.isHidden = false
            waveformView.setAnimating(true, color: .systemIndigo)
            spinner.isHidden = false
            spinner.startAnimation(nil)
            statusMessageLabel.textColor = .labelColor
            statusMessageLabel.stringValue = "等待上屏…"
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false
            textView.isEditable = true

        case .translating(_, let sourceText):
            waveformView.isHidden = true
            waveformView.setAnimating(false, color: .systemIndigo)
            spinner.isHidden = false
            spinner.startAnimation(nil)
            statusMessageLabel.textColor = NSColor(calibratedRed: 0.38, green: 0.52, blue: 1.0, alpha: 1)
            statusMessageLabel.stringValue = "翻译中…"
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false
            textView.isEditable = false
            if textView.string.isEmpty {
                textView.string = sourceText
            }
            placeholderLabel.isHidden = !textView.string.isEmpty

        case .pasting:
            waveformView.isHidden = true
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            statusMessageLabel.textColor = .systemGreen
            statusMessageLabel.stringValue = "✓ 正在回填"
            hintBadge.isHidden = true
            textView.isEditable = false

        case .error(let message, let sourceText):
            waveformView.isHidden = true
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            statusMessageLabel.textColor = .systemRed
            statusMessageLabel.stringValue = message
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false
            textView.isEditable = false
            settingsButton.isHidden = false
            if let sourceText, !sourceText.isEmpty {
                textView.string = sourceText
                placeholderLabel.isHidden = true
                lastErrorSourceText = sourceText
                copyButton.isHidden = false
                activePassiveMode = .retry(sourceText: sourceText)
                primaryActionButton.title = "重试 ↵"
                primaryActionButton.isHidden = false
            }
        }
    }

    public func hide() {
        cancelPendingTimers()
        activePassiveMode = .none
        orbView?.stopAnimations()
        spinner?.stopAnimation(nil)
        waveformView?.setAnimating(false, color: .systemCyan)
        panel?.orderOut(nil)
    }

    public func textDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTextView else { return }
        placeholderLabel.isHidden = !tv.string.isEmpty
        if tv.hasMarkedText() {
            return
        }
        onTextCommittedChange?(tv.string)
    }

    // MARK: - Doubao Voice Bar Window Anchoring

    private func scheduleDoubaoAnchorRecheck(for form: HUDVisualForm) {
        for delay in [0.15, 0.34] {
            let item = DispatchWorkItem { [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                if let barRect = self.locateDoubaoVoiceBarFrame() {
                    self.lastDoubaoBarFrame = barRect
                    self.lastDoubaoBarSeenAt = Date()
                    self.positionPanel(panel, anchoredTo: barRect, form: form, animated: true)
                }
            }
            anchorRecheckItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func locateDoubaoVoiceBarFrame() -> NSRect? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let primaryTop = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 900
        var bestMatch: NSRect?

        for info in rawList {
            guard let owner = info[kCGWindowOwnerName as String] as? String else { continue }
            let lowerOwner = owner.lowercased()
            let isDoubaoIME = lowerOwner.contains("doubaoime")
                || lowerOwner.contains("豆包输入法")
                || (lowerOwner == "doubao")
            guard isDoubaoIME else { continue }

            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict) else {
                continue
            }

            // Doubao's voice bar is a compact floating strip (typically ~80-360pt wide, ~28-96pt tall)
            guard cgRect.width >= 36, cgRect.width <= 520,
                  cgRect.height >= 24, cgRect.height <= 120 else {
                continue
            }
            // Ignore menu bar status items at y == 0
            if cgRect.origin.y < 30 { continue }

            let appKitY = primaryTop - cgRect.origin.y - cgRect.height
            let appKitRect = NSRect(x: cgRect.origin.x, y: appKitY, width: cgRect.width, height: cgRect.height)

            // Prefer the lower-positioned floating voice bar over candidate panels if multiple exist
            if let existing = bestMatch {
                if appKitRect.minY < existing.minY {
                    bestMatch = appKitRect
                }
            } else {
                bestMatch = appKitRect
            }
        }
        return bestMatch
    }

    private func positionPanelNearDoubaoOrScreen(
        _ panel: NSPanel,
        form: HUDVisualForm,
        preferCenterBottom: Bool
    ) {
        if !preferCenterBottom {
            if let liveBar = locateDoubaoVoiceBarFrame() {
                lastDoubaoBarFrame = liveBar
                lastDoubaoBarSeenAt = Date()
                positionPanel(panel, anchoredTo: liveBar, form: form, animated: false)
                return
            }
            if let cachedBar = lastDoubaoBarFrame,
               let seenAt = lastDoubaoBarSeenAt,
               Date().timeIntervalSince(seenAt) < 600 {
                positionPanel(panel, anchoredTo: cachedBar, form: form, animated: false)
                return
            }
        }

        let screen = activeScreenForPointer()
        guard let visibleFrame = screen?.visibleFrame else { return }

        let size = panel.frame.size
        let x: CGFloat
        let y: CGFloat
        if preferCenterBottom || form == .expandedCard {
            x = visibleFrame.midX - size.width / 2
            y = visibleFrame.minY + 92
        } else {
            // Default dock right next to Doubao's bottom-center voice bar location
            x = min(visibleFrame.maxX - size.width - 14, visibleFrame.midX + 104)
            y = visibleFrame.minY + 34
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func positionPanel(
        _ panel: NSPanel,
        anchoredTo doubaoBar: NSRect,
        form: HUDVisualForm,
        animated: Bool
    ) {
        let size = panel.frame.size
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(doubaoBar) }) ?? activeScreenForPointer()
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let rawX: CGFloat
        let rawY: CGFloat
        if form == .expandedCard {
            rawX = doubaoBar.midX - size.width / 2
            rawY = doubaoBar.maxY + 12
        } else {
            // Sit cleanly right beside Doubao's voice input bar (10pt gap, vertically centered)
            rawX = doubaoBar.maxX + 10
            rawY = doubaoBar.midY - size.height / 2
        }

        let clampedX = max(visible.minX + 12, min(visible.maxX - size.width - 12, rawX))
        let clampedY = max(visible.minY + 10, min(visible.maxY - size.height - 10, rawY))
        let targetFrame = NSRect(origin: NSPoint(x: clampedX, y: clampedY), size: size)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrameOrigin(targetFrame.origin)
        }
    }

    private func activeScreenForPointer() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    // MARK: - Layout & Styling

    private func applyVisualForm(_ form: HUDVisualForm, targetWidth: CGFloat, animated: Bool) {
        guard let panel else { return }
        currentForm = form

        let targetHeight: CGFloat
        let cornerRadius: CGFloat

        switch form {
        case .orb:
            targetHeight = Self.orbDiameter
            cornerRadius = Self.orbDiameter / 2
            orbView.isHidden = false
            topRow.isHidden = true
            divider.isHidden = true
            scrollView.isHidden = true
            accentStrip.isHidden = true
            visualEffect.layer?.backgroundColor = NSColor.clear.cgColor
            visualEffect.layer?.borderWidth = 0

        case .compactPill:
            targetHeight = Self.compactPillHeight
            cornerRadius = Self.compactPillHeight / 2
            orbView.isHidden = false
            topRow.isHidden = false
            divider.isHidden = true
            scrollView.isHidden = true
            accentStrip.isHidden = true
            statusBadgeLabel.isHidden = true
            visualEffect.layer?.backgroundColor = NSColor(calibratedRed: 0.055, green: 0.059, blue: 0.075, alpha: 0.94).cgColor
            visualEffect.layer?.borderWidth = 0.8
            topRowLeadingConstraint.constant = Self.orbDiameter + 4
            topRowTopConstraint.constant = 8

        case .expandedCard:
            targetHeight = Self.expandedCardHeight
            cornerRadius = 18
            orbView.isHidden = true
            topRow.isHidden = false
            divider.isHidden = false
            scrollView.isHidden = false
            accentStrip.isHidden = false
            statusBadgeLabel.isHidden = false
            visualEffect.layer?.backgroundColor = NSColor(calibratedRed: 0.065, green: 0.070, blue: 0.088, alpha: 0.96).cgColor
            visualEffect.layer?.borderWidth = 0.8
            topRowLeadingConstraint.constant = 14
            topRowTopConstraint.constant = 11
        }

        visualEffect.layer?.cornerRadius = cornerRadius
        accentGradient.frame = CGRect(x: 0, y: 0, width: targetWidth, height: 3)

        let newSize = NSSize(width: targetWidth, height: targetHeight)
        if panel.frame.size != newSize {
            let newFrame = NSRect(origin: panel.frame.origin, size: newSize)
            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.14
                    panel.animator().setFrame(newFrame, display: true)
                }
            } else {
                panel.setFrame(newFrame, display: true)
            }
        }
    }

    private func computeCompactPillWidth() -> CGFloat {
        statusMessageLabel.sizeToFit()
        hintBadge.sizeToFit()

        var width: CGFloat = Self.orbDiameter + 18
        width += min(statusMessageLabel.fittingSize.width, 190) + 10
        if !primaryActionButton.isHidden {
            primaryActionButton.sizeToFit()
            width += primaryActionButton.fittingSize.width + 6
        }
        if !copyButton.isHidden {
            copyButton.sizeToFit()
            width += copyButton.fittingSize.width + 6
        }
        if !settingsButton.isHidden {
            settingsButton.sizeToFit()
            width += settingsButton.fittingSize.width + 6
        }
        if !hintBadge.isHidden {
            width += hintBadge.fittingSize.width + 6
        }
        return min(Self.compactMaxWidth, max(Self.compactMinWidth, ceil(width)))
    }

    private func color(for tone: PassiveHUDTone) -> NSColor {
        switch tone {
        case .neutral: return .labelColor
        case .working: return NSColor(calibratedRed: 0.42, green: 0.62, blue: 1.0, alpha: 1)
        case .success: return .systemGreen
        case .warning: return .systemOrange
        case .error: return .systemRed
        }
    }

    private func configureActionButtons(mode: PassiveHUDActionMode, isError: Bool) {
        switch mode {
        case .none:
            primaryActionButton.isHidden = true
            copyButton.isHidden = true
            settingsButton.isHidden = !isError
            lastErrorSourceText = nil
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false

        case .translateNow:
            primaryActionButton.title = "立即 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = nil
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false

        case .retry(let source):
            primaryActionButton.title = "重试 ↵"
            primaryActionButton.isHidden = false
            copyButton.title = "复制"
            copyButton.isHidden = source.isEmpty
            settingsButton.isHidden = false
            lastErrorSourceText = source
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false

        case .rescueInput:
            primaryActionButton.title = "强抓 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = nil
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false

        case .copyResult(let translated):
            primaryActionButton.title = "复制 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = translated
            hintBadge.stringValue = " ESC "
            hintBadge.isHidden = false
        }
    }

    private func fadeOutAndHide() {
        guard let panel, panel.isVisible else {
            hide()
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.hide()
                self?.panel?.alphaValue = 1
            }
        })
    }

    private func cancelPendingTimers() {
        autoHideWorkItem?.cancel()
        autoHideWorkItem = nil
        for item in anchorRecheckItems {
            item.cancel()
        }
        anchorRecheckItems.removeAll()
    }

    private func ensurePanel() {
        if panel != nil { return }

        let rect = NSRect(x: 0, y: 0, width: Self.orbDiameter, height: Self.orbDiameter)
        let panel = CapturePanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        visualEffect = NSVisualEffectView(frame: rect)
        visualEffect.autoresizingMask = [.width, .height]
        visualEffect.appearance = NSAppearance(named: .darkAqua)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = Self.orbDiameter / 2
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 0.8
        visualEffect.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor

        accentStrip = NSView()
        accentStrip.wantsLayer = true
        accentStrip.isHidden = true
        accentGradient = CAGradientLayer()
        accentGradient.colors = [
            NSColor(calibratedRed: 0.25, green: 0.35, blue: 0.95, alpha: 0.95).cgColor,
            NSColor(calibratedRed: 0.30, green: 0.85, blue: 1.0, alpha: 0.95).cgColor,
            NSColor(calibratedRed: 0.56, green: 0.32, blue: 0.94, alpha: 0.95).cgColor
        ]
        accentGradient.startPoint = CGPoint(x: 0, y: 0.5)
        accentGradient.endPoint = CGPoint(x: 1, y: 0.5)
        accentGradient.frame = CGRect(x: 0, y: 0, width: Self.expandedCardWidth, height: 3)
        accentStrip.layer?.addSublayer(accentGradient)
        accentStrip.translatesAutoresizingMaskIntoConstraints = false

        orbView = VectorOrbView(frame: NSRect(x: 0, y: 0, width: Self.orbDiameter, height: Self.orbDiameter))
        orbView.translatesAutoresizingMaskIntoConstraints = false

        waveformView = LiveWaveformView(frame: NSRect(x: 0, y: 0, width: 20, height: 14))
        waveformView.translatesAutoresizingMaskIntoConstraints = false

        statusBadgeLabel = NSTextField(labelWithString: " EN ")
        statusBadgeLabel.font = .systemFont(ofSize: 10.5, weight: .bold)
        statusBadgeLabel.textColor = .white
        statusBadgeLabel.backgroundColor = NSColor(calibratedRed: 0.27, green: 0.35, blue: 0.86, alpha: 1.0)
        statusBadgeLabel.drawsBackground = true
        statusBadgeLabel.wantsLayer = true
        statusBadgeLabel.layer?.cornerRadius = 6
        statusBadgeLabel.layer?.masksToBounds = true
        statusBadgeLabel.translatesAutoresizingMaskIntoConstraints = false

        spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false

        statusMessageLabel = NSTextField(labelWithString: "")
        statusMessageLabel.font = .systemFont(ofSize: 12, weight: .medium)
        statusMessageLabel.lineBreakMode = .byTruncatingTail
        statusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusMessageLabel.translatesAutoresizingMaskIntoConstraints = false

        hintBadge = NSTextField(labelWithString: " ESC ")
        hintBadge.font = .monospacedSystemFont(ofSize: 9.5, weight: .medium)
        hintBadge.textColor = .secondaryLabelColor
        hintBadge.backgroundColor = NSColor.white.withAlphaComponent(0.08)
        hintBadge.drawsBackground = true
        hintBadge.wantsLayer = true
        hintBadge.layer?.cornerRadius = 5
        hintBadge.layer?.masksToBounds = true
        hintBadge.translatesAutoresizingMaskIntoConstraints = false

        primaryActionButton = NSButton(title: "重试 ↵", target: self, action: #selector(handlePrimaryAction))
        primaryActionButton.bezelStyle = .rounded
        primaryActionButton.controlSize = .mini
        primaryActionButton.font = .systemFont(ofSize: 11, weight: .medium)
        primaryActionButton.isHidden = true
        primaryActionButton.translatesAutoresizingMaskIntoConstraints = false

        copyButton = NSButton(title: "复制", target: self, action: #selector(handleCopySource))
        copyButton.bezelStyle = .rounded
        copyButton.controlSize = .mini
        copyButton.font = .systemFont(ofSize: 11)
        copyButton.isHidden = true
        copyButton.translatesAutoresizingMaskIntoConstraints = false

        settingsButton = NSButton(title: "设置", target: self, action: #selector(handleOpenSettings))
        settingsButton.bezelStyle = .rounded
        settingsButton.controlSize = .mini
        settingsButton.font = .systemFont(ofSize: 11)
        settingsButton.isHidden = true
        settingsButton.translatesAutoresizingMaskIntoConstraints = false

        scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.isHidden = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView = CaptureTextView()
        textView.delegate = self
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 14.5, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .systemCyan
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.onEscapeKey = { [weak self] in self?.onCancelRequested?() }
        scrollView.documentView = textView

        placeholderLabel = NSTextField(labelWithString: "豆包识别的文字将在此中转…")
        placeholderLabel.font = .systemFont(ofSize: 13.5)
        placeholderLabel.textColor = .tertiaryLabelColor
        placeholderLabel.isHidden = true
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false

        topRow = NSStackView(views: [
            statusBadgeLabel,
            waveformView,
            spinner,
            statusMessageLabel,
            primaryActionButton,
            copyButton,
            settingsButton,
            hintBadge
        ])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 6
        topRow.isHidden = true
        topRow.translatesAutoresizingMaskIntoConstraints = false

        divider = NSBox()
        divider.boxType = .separator
        divider.alphaValue = 0.45
        divider.isHidden = true
        divider.translatesAutoresizingMaskIntoConstraints = false

        visualEffect.addSubview(accentStrip)
        visualEffect.addSubview(orbView)
        visualEffect.addSubview(topRow)
        visualEffect.addSubview(divider)
        visualEffect.addSubview(scrollView)
        visualEffect.addSubview(placeholderLabel)

        topRowLeadingConstraint = topRow.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: Self.orbDiameter + 4)
        topRowTopConstraint = topRow.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 7)

        NSLayoutConstraint.activate([
            accentStrip.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            accentStrip.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            accentStrip.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
            accentStrip.heightAnchor.constraint(equalToConstant: 3),

            orbView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            orbView.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            orbView.widthAnchor.constraint(equalToConstant: Self.orbDiameter),
            orbView.heightAnchor.constraint(equalToConstant: Self.orbDiameter),

            waveformView.widthAnchor.constraint(equalToConstant: 20),
            waveformView.heightAnchor.constraint(equalToConstant: 14),

            topRowTopConstraint,
            topRowLeadingConstraint,
            topRow.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -11),
            topRow.heightAnchor.constraint(equalToConstant: 24),

            divider.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 8),
            divider.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 14),
            divider.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -14),

            scrollView.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 5),
            scrollView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 12),
            scrollView.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -12),
            scrollView.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor, constant: -9),

            placeholderLabel.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 6),
            placeholderLabel.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 5)
        ])

        panel.contentView = visualEffect
        self.panel = panel
    }

    @objc private func handlePrimaryAction() {
        triggerPrimaryAction()
    }

    @objc private func handleCopySource() {
        guard let source = lastErrorSourceText else { return }
        onCopySourceRequested?(source)
        onCancelRequested?()
    }

    @objc private func handleOpenSettings() {
        onCancelRequested?()
        onOpenSettingsRequested?()
    }
}
