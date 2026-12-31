import AppKit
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

    private static let compactPillHeight: CGFloat = 38
    private static let compactMinWidth: CGFloat = 188
    private static let compactMaxWidth: CGFloat = 460
    private static let expandedCardWidth: CGFloat = 480
    private static let expandedCardHeight: CGFloat = 116

    private var panel: CapturePanel?
    private var visualEffect: NSVisualEffectView!
    private var accentStrip: NSView!
    private var accentGradient: CAGradientLayer!
    private var topRow: NSStackView!
    private var divider: NSBox!
    private var scrollView: NSScrollView!

    private var captureDotView: NSView!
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

    private var topRowTopConstraint: NSLayoutConstraint!
    private var lastErrorSourceText: String?
    private var activePassiveMode: PassiveHUDActionMode = .none
    private var autoHideWorkItem: DispatchWorkItem?
    private var isExpandedLayout = false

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
    /// Expands to show an editable text box for relay dictation.
    public func showAndFocus(preset: TranslationPreset, state: BridgeState) {
        autoHideWorkItem?.cancel()
        ensurePanel()
        guard let panel else { return }

        activePassiveMode = .none
        captureDotView.isHidden = true
        primaryActionButton.isHidden = true
        textView.string = ""
        placeholderLabel.isHidden = false
        lastErrorSourceText = nil

        applyLayout(expanded: true, targetWidth: Self.expandedCardWidth, animated: false)
        positionPanelOnActiveScreen(panel, anchoredAtBottom: true)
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

    /// Shows a minimalist, non-activating pill (38pt tall, inspired by Doubao / Dynamic Island)
    /// without stealing keyboard focus or cluttering the chat window.
    /// Expands into a compact card ONLY when `expandedBodyText` is non-empty (e.g. read-only page selection preview).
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
        autoHideWorkItem?.cancel()
        ensurePanel()
        guard let panel else { return }

        let wasVisible = panel.isVisible
        activePassiveMode = actionMode

        statusBadgeLabel.stringValue = " \(preset.shortLabel) "
        statusMessageLabel.stringValue = status
        statusMessageLabel.textColor = color(for: tone)

        if let isWarning = captureIndicatorWarning {
            captureDotView.isHidden = false
            captureDotView.layer?.backgroundColor = (isWarning ? NSColor.systemOrange : NSColor.systemGreen).cgColor
        } else {
            captureDotView.isHidden = true
        }

        configureActionButtons(mode: actionMode, isError: tone == .error)

        waveformView.isHidden = !showWaveform
        waveformView.setAnimating(showWaveform, color: NSColor(calibratedRed: 0.34, green: 0.85, blue: 1.0, alpha: 1))

        if isSpinning {
            spinner.isHidden = false
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
            spinner.isHidden = true
        }

        let bodyText = expandedBodyText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let shouldExpand = !bodyText.isEmpty

        if shouldExpand {
            textView.isEditable = false
            textView.string = bodyText
            placeholderLabel.isHidden = true
            applyLayout(expanded: true, targetWidth: Self.expandedCardWidth, animated: wasVisible)
        } else {
            textView.isEditable = false
            textView.string = ""
            placeholderLabel.isHidden = true
            let idealWidth = computeCompactPillWidth()
            applyLayout(expanded: false, targetWidth: idealWidth, animated: wasVisible)
        }

        positionPanelOnActiveScreen(panel, anchoredAtBottom: false)

        if !wasVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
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
        captureDotView.isHidden = true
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
        autoHideWorkItem?.cancel()
        autoHideWorkItem = nil
        activePassiveMode = .none
        spinner?.stopAnimation(nil)
        waveformView?.setAnimating(false, color: .systemCyan)
        panel?.orderOut(nil)
    }

    private func fadeOutAndHide() {
        guard let panel, panel.isVisible else {
            hide()
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.hide()
                self?.panel?.alphaValue = 1
            }
        })
    }

    public func textDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTextView else { return }
        placeholderLabel.isHidden = !tv.string.isEmpty
        if tv.hasMarkedText() {
            return
        }
        onTextCommittedChange?(tv.string)
    }

    // MARK: - Private Layout & Styling

    private func color(for tone: PassiveHUDTone) -> NSColor {
        switch tone {
        case .neutral: return .labelColor
        case .working: return NSColor(calibratedRed: 0.42, green: 0.58, blue: 1.0, alpha: 1)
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

    private func computeCompactPillWidth() -> CGFloat {
        topRow.layoutSubtreeIfNeeded()
        statusBadgeLabel.sizeToFit()
        statusMessageLabel.sizeToFit()
        hintBadge.sizeToFit()

        var width: CGFloat = 28 // horizontal padding
        width += statusBadgeLabel.fittingSize.width + 6
        if !captureDotView.isHidden { width += 12 }
        if !waveformView.isHidden { width += 26 }
        if !spinner.isHidden { width += 20 }
        width += min(statusMessageLabel.fittingSize.width, 210) + 10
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

    private func applyLayout(expanded: Bool, targetWidth: CGFloat, animated: Bool) {
        guard let panel else { return }
        isExpandedLayout = expanded

        let targetHeight = expanded ? Self.expandedCardHeight : Self.compactPillHeight
        let targetCornerRadius: CGFloat = expanded ? 18 : (Self.compactPillHeight / 2)

        divider.isHidden = !expanded
        scrollView.isHidden = !expanded
        accentStrip.isHidden = !expanded
        topRowTopConstraint.constant = expanded ? 11 : 7

        visualEffect.layer?.cornerRadius = targetCornerRadius
        accentGradient.frame = CGRect(x: 0, y: 0, width: targetWidth, height: 3)

        let newSize = NSSize(width: targetWidth, height: targetHeight)
        if panel.frame.size != newSize {
            let oldMidX = panel.frame.midX
            let oldMaxY = panel.frame.maxY
            let newFrame = NSRect(
                x: oldMidX - targetWidth / 2,
                y: oldMaxY - targetHeight,
                width: targetWidth,
                height: targetHeight
            )
            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.12
                    panel.animator().setFrame(newFrame, display: true)
                }
            } else {
                panel.setFrame(newFrame, display: true)
            }
        }
    }

    private func ensurePanel() {
        if panel != nil { return }

        let rect = NSRect(x: 0, y: 0, width: 240, height: Self.compactPillHeight)
        let panel = CapturePanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        visualEffect = NSVisualEffectView(frame: rect)
        visualEffect.autoresizingMask = [.width, .height]
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = Self.compactPillHeight / 2
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 1.0
        visualEffect.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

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

        captureDotView = NSView()
        captureDotView.wantsLayer = true
        captureDotView.layer?.cornerRadius = 3.5
        captureDotView.layer?.backgroundColor = NSColor.systemGreen.cgColor
        captureDotView.isHidden = true
        captureDotView.translatesAutoresizingMaskIntoConstraints = false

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
        statusMessageLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        statusMessageLabel.lineBreakMode = .byTruncatingTail
        statusMessageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        statusMessageLabel.translatesAutoresizingMaskIntoConstraints = false

        hintBadge = NSTextField(labelWithString: " ESC ")
        hintBadge.font = .monospacedSystemFont(ofSize: 10, weight: .medium)
        hintBadge.textColor = .secondaryLabelColor
        hintBadge.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08)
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
            captureDotView,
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
        topRow.translatesAutoresizingMaskIntoConstraints = false

        divider = NSBox()
        divider.boxType = .separator
        divider.alphaValue = 0.45
        divider.isHidden = true
        divider.translatesAutoresizingMaskIntoConstraints = false

        visualEffect.addSubview(accentStrip)
        visualEffect.addSubview(topRow)
        visualEffect.addSubview(divider)
        visualEffect.addSubview(scrollView)
        visualEffect.addSubview(placeholderLabel)

        topRowTopConstraint = topRow.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 7)

        NSLayoutConstraint.activate([
            accentStrip.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            accentStrip.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            accentStrip.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
            accentStrip.heightAnchor.constraint(equalToConstant: 3),

            captureDotView.widthAnchor.constraint(equalToConstant: 7),
            captureDotView.heightAnchor.constraint(equalToConstant: 7),

            waveformView.widthAnchor.constraint(equalToConstant: 20),
            waveformView.heightAnchor.constraint(equalToConstant: 14),

            topRowTopConstraint,
            topRow.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 13),
            topRow.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -13),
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

    private func positionPanelOnActiveScreen(_ panel: NSPanel, anchoredAtBottom: Bool) {
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = activeScreen?.visibleFrame else { return }
        let x = visibleFrame.midX - panel.frame.width / 2
        let y: CGFloat
        if anchoredAtBottom {
            y = visibleFrame.minY + 104
        } else {
            // Top-center Dynamic Island style: completely avoids chat input boxes & Doubao's bottom bar
            y = visibleFrame.maxY - panel.frame.height - 14
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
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
