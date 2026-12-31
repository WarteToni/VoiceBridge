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

    private var panel: CapturePanel?
    private var waveformView: LiveWaveformView!
    private var statusBadgeLabel: NSTextField!
    private var channelBadgeLabel: NSTextField!
    private var statusMessageLabel: NSTextField!
    private var hintBadge: NSTextField!
    private var spinner: NSProgressIndicator!
    private var textView: CaptureTextView!
    private var placeholderLabel: NSTextField!
    private var primaryActionButton: NSButton!
    private var copyButton: NSButton!
    private var settingsButton: NSButton!
    private var lastErrorSourceText: String?
    private var activePassiveMode: PassiveHUDActionMode = .none
    private var autoHideWorkItem: DispatchWorkItem?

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

    public func showAndFocus(preset: TranslationPreset, state: BridgeState) {
        autoHideWorkItem?.cancel()
        ensurePanel()
        guard let panel else { return }

        activePassiveMode = .none
        channelBadgeLabel.isHidden = true
        primaryActionButton.isHidden = true
        textView.string = ""
        placeholderLabel.isHidden = false
        lastErrorSourceText = nil
        positionPanelOnActiveScreen(panel)
        update(preset: preset, state: state)

        panel.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    /// Shows the glass HUD pill passively WITHOUT activating or stealing keyboard focus
    /// from the user's current app or Doubao Input Method.
    public func showPassiveBanner(
        preset: TranslationPreset,
        status: String,
        preview: String,
        placeholder: String = "按住豆包原键说完后，整理好的中文将自动替换为译文…",
        channelBadge: String? = nil,
        channelBadgeWarning: Bool = false,
        showWaveform: Bool,
        isSpinning: Bool,
        isError: Bool,
        actionMode: PassiveHUDActionMode = .none,
        autoHideAfterSeconds: Double? = nil
    ) {
        autoHideWorkItem?.cancel()
        ensurePanel()
        guard let panel else { return }

        let wasVisible = panel.isVisible
        if !wasVisible {
            positionPanelOnActiveScreen(panel)
        }

        activePassiveMode = actionMode
        statusBadgeLabel.stringValue = "  \(preset.shortLabel)  "
        statusMessageLabel.stringValue = status
        statusMessageLabel.textColor = isError
            ? .systemRed
            : (isSpinning ? NSColor(calibratedRed: 0.38, green: 0.52, blue: 1.0, alpha: 1) : .labelColor)

        if let channelBadge, !channelBadge.isEmpty {
            channelBadgeLabel.stringValue = " \(channelBadge) "
            channelBadgeLabel.backgroundColor = channelBadgeWarning
                ? NSColor.systemOrange.withAlphaComponent(0.22)
                : NSColor.systemGreen.withAlphaComponent(0.20)
            channelBadgeLabel.textColor = channelBadgeWarning ? .systemOrange : .systemGreen
            channelBadgeLabel.isHidden = false
        } else {
            channelBadgeLabel.isHidden = true
        }

        configureActionButtons(mode: actionMode, preview: preview, isError: isError)

        waveformView.isHidden = !showWaveform
        waveformView.setAnimating(showWaveform, color: NSColor(calibratedRed: 0.34, green: 0.85, blue: 1.0, alpha: 1))

        if isSpinning {
            spinner.isHidden = false
            spinner.startAnimation(nil)
        } else {
            spinner.stopAnimation(nil)
            spinner.isHidden = true
        }

        textView.isEditable = false
        textView.string = preview
        placeholderLabel.stringValue = placeholder
        placeholderLabel.isHidden = !preview.isEmpty

        if !wasVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                panel.animator().alphaValue = 1
            }
        }

        if let delay = autoHideAfterSeconds {
            let item = DispatchWorkItem { [weak self] in
                self?.hide()
            }
            autoHideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    public func update(preset: TranslationPreset, state: BridgeState) {
        guard panel != nil else { return }

        statusBadgeLabel.stringValue = "  \(preset.shortLabel)  "
        channelBadgeLabel.isHidden = true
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
                statusMessageLabel.stringValue = "正在聆听 · 松手后自动翻译回填"
                placeholderLabel.stringValue = "豆包识别的文字将在此实时中转…"
            } else {
                statusMessageLabel.stringValue = "已就绪 · 请按豆包原键说话，说完自动翻译"
                placeholderLabel.stringValue = "按住豆包语音键开始说话…"
            }
            hintBadge.stringValue = " ESC 取消 "
            textView.isEditable = true

        case .capturing:
            waveformView.isHidden = false
            waveformView.setAnimating(true, color: .systemIndigo)
            spinner.isHidden = false
            spinner.startAnimation(nil)
            statusMessageLabel.textColor = .labelColor
            statusMessageLabel.stringValue = "等待豆包整理上屏…"
            hintBadge.stringValue = " ESC 取消 "
            textView.isEditable = true

        case .translating(_, let sourceText):
            waveformView.isHidden = true
            waveformView.setAnimating(false, color: .systemIndigo)
            spinner.isHidden = false
            spinner.startAnimation(nil)
            statusMessageLabel.textColor = NSColor(calibratedRed: 0.38, green: 0.52, blue: 1.0, alpha: 1)
            statusMessageLabel.stringValue = "正在翻译为 \(preset.name)…"
            hintBadge.stringValue = " ESC 取消 "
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
            statusMessageLabel.stringValue = "翻译完成 · 正在回填至原输入框"
            hintBadge.stringValue = ""
            textView.isEditable = false

        case .error(let message, let sourceText):
            waveformView.isHidden = true
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            statusMessageLabel.textColor = .systemRed
            statusMessageLabel.stringValue = message
            hintBadge.stringValue = " ESC 关闭 "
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

    public func textDidChange(_ notification: Notification) {
        guard let tv = notification.object as? NSTextView else { return }
        placeholderLabel.isHidden = !tv.string.isEmpty
        if tv.hasMarkedText() {
            return
        }
        onTextCommittedChange?(tv.string)
    }

    // MARK: - Private UI Setup

    private func configureActionButtons(mode: PassiveHUDActionMode, preview: String, isError: Bool) {
        switch mode {
        case .none:
            primaryActionButton.isHidden = true
            copyButton.isHidden = !(isError && !preview.isEmpty)
            settingsButton.isHidden = !isError
            lastErrorSourceText = isError ? preview : nil
            hintBadge.stringValue = isError ? " ESC 关闭 " : " ESC 取消 "

        case .translateNow:
            primaryActionButton.title = "立即翻译 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = nil
            hintBadge.stringValue = " ESC 取消 "

        case .retry(let source):
            primaryActionButton.title = "重试 ↵"
            primaryActionButton.isHidden = false
            copyButton.title = "复制原文"
            copyButton.isHidden = source.isEmpty
            settingsButton.isHidden = false
            lastErrorSourceText = source
            hintBadge.stringValue = " ESC 关闭 "

        case .rescueInput:
            primaryActionButton.title = "强抓翻译 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = nil
            hintBadge.stringValue = " ESC 关闭 "

        case .copyResult(let translated):
            primaryActionButton.title = "复制译文 ↵"
            primaryActionButton.isHidden = false
            copyButton.isHidden = true
            settingsButton.isHidden = true
            lastErrorSourceText = translated
            hintBadge.stringValue = " ESC 关闭 "
        }
    }

    private func ensurePanel() {
        if panel != nil { return }

        let rect = NSRect(x: 0, y: 0, width: 540, height: 128)
        let panel = CapturePanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        let visualEffect = NSVisualEffectView(frame: rect)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 20
        visualEffect.layer?.masksToBounds = true
        visualEffect.layer?.borderWidth = 1.0
        visualEffect.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor

        let accentStrip = NSView()
        accentStrip.wantsLayer = true
        let grad = CAGradientLayer()
        grad.colors = [
            NSColor(calibratedRed: 0.25, green: 0.35, blue: 0.95, alpha: 0.95).cgColor,
            NSColor(calibratedRed: 0.30, green: 0.85, blue: 1.0, alpha: 0.95).cgColor,
            NSColor(calibratedRed: 0.56, green: 0.32, blue: 0.94, alpha: 0.95).cgColor
        ]
        grad.startPoint = CGPoint(x: 0, y: 0.5)
        grad.endPoint = CGPoint(x: 1, y: 0.5)
        grad.frame = CGRect(x: 0, y: 0, width: 540, height: 3)
        accentStrip.layer?.addSublayer(grad)
        accentStrip.translatesAutoresizingMaskIntoConstraints = false

        waveformView = LiveWaveformView(frame: NSRect(x: 0, y: 0, width: 22, height: 16))
        waveformView.translatesAutoresizingMaskIntoConstraints = false

        statusBadgeLabel = NSTextField(labelWithString: "  EN  ")
        statusBadgeLabel.font = .systemFont(ofSize: 11, weight: .bold)
        statusBadgeLabel.textColor = .white
        statusBadgeLabel.backgroundColor = NSColor(calibratedRed: 0.27, green: 0.35, blue: 0.86, alpha: 1.0)
        statusBadgeLabel.drawsBackground = true
        statusBadgeLabel.wantsLayer = true
        statusBadgeLabel.layer?.cornerRadius = 6
        statusBadgeLabel.layer?.masksToBounds = true
        statusBadgeLabel.translatesAutoresizingMaskIntoConstraints = false

        channelBadgeLabel = NSTextField(labelWithString: "")
        channelBadgeLabel.font = .systemFont(ofSize: 10, weight: .semibold)
        channelBadgeLabel.drawsBackground = true
        channelBadgeLabel.wantsLayer = true
        channelBadgeLabel.layer?.cornerRadius = 5
        channelBadgeLabel.layer?.masksToBounds = true
        channelBadgeLabel.isHidden = true
        channelBadgeLabel.translatesAutoresizingMaskIntoConstraints = false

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

        hintBadge = NSTextField(labelWithString: " ESC 取消 ")
        hintBadge.font = .monospacedSystemFont(ofSize: 10.5, weight: .medium)
        hintBadge.textColor = .secondaryLabelColor
        hintBadge.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08)
        hintBadge.drawsBackground = true
        hintBadge.wantsLayer = true
        hintBadge.layer?.cornerRadius = 5
        hintBadge.layer?.masksToBounds = true
        hintBadge.translatesAutoresizingMaskIntoConstraints = false

        primaryActionButton = NSButton(title: "重试 ↵", target: self, action: #selector(handlePrimaryAction))
        primaryActionButton.bezelStyle = .rounded
        primaryActionButton.controlSize = .small
        primaryActionButton.isHidden = true
        primaryActionButton.translatesAutoresizingMaskIntoConstraints = false

        copyButton = NSButton(title: "复制原文", target: self, action: #selector(handleCopySource))
        copyButton.bezelStyle = .rounded
        copyButton.controlSize = .small
        copyButton.isHidden = true
        copyButton.translatesAutoresizingMaskIntoConstraints = false

        settingsButton = NSButton(title: "设置", target: self, action: #selector(handleOpenSettings))
        settingsButton.bezelStyle = .rounded
        settingsButton.controlSize = .small
        settingsButton.isHidden = true
        settingsButton.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView = CaptureTextView()
        textView.delegate = self
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 15, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .systemCyan
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.textContainerInset = NSSize(width: 2, height: 6)
        textView.onEscapeKey = { [weak self] in self?.onCancelRequested?() }
        scrollView.documentView = textView

        placeholderLabel = NSTextField(labelWithString: "豆包识别的文字将在此实时中转…")
        placeholderLabel.font = .systemFont(ofSize: 14)
        placeholderLabel.textColor = .tertiaryLabelColor
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false

        let topRow = NSStackView(views: [
            statusBadgeLabel,
            channelBadgeLabel,
            waveformView,
            spinner,
            statusMessageLabel,
            NSView(),
            primaryActionButton,
            copyButton,
            settingsButton,
            hintBadge
        ])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 7
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator
        divider.alphaValue = 0.5
        divider.translatesAutoresizingMaskIntoConstraints = false

        visualEffect.addSubview(accentStrip)
        visualEffect.addSubview(topRow)
        visualEffect.addSubview(divider)
        visualEffect.addSubview(scrollView)
        visualEffect.addSubview(placeholderLabel)

        NSLayoutConstraint.activate([
            accentStrip.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            accentStrip.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            accentStrip.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
            accentStrip.heightAnchor.constraint(equalToConstant: 3),

            waveformView.widthAnchor.constraint(equalToConstant: 22),
            waveformView.heightAnchor.constraint(equalToConstant: 16),

            topRow.topAnchor.constraint(equalTo: accentStrip.bottomAnchor, constant: 11),
            topRow.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 16),
            topRow.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -16),

            divider.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 9),
            divider.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 16),
            divider.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -16),

            scrollView.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 14),
            scrollView.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -14),
            scrollView.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor, constant: -10),

            placeholderLabel.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 6),
            placeholderLabel.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 6)
        ])

        panel.contentView = visualEffect
        self.panel = panel
    }

    private func positionPanelOnActiveScreen(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visibleFrame = activeScreen?.visibleFrame else { return }
        let x = visibleFrame.midX - panel.frame.width / 2
        let y = visibleFrame.minY + 104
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
