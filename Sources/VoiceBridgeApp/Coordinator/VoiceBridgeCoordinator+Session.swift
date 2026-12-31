import AppKit
import Foundation
import VoiceBridgeCore

extension VoiceBridgeCoordinator {
    func wireCallbacks() {
        hotkeyMonitor.isHUDActiveProvider = { [weak self] in
            guard let self else { return false }
            return self.stateMachine.state.isActiveSession || self.isNativeInterceptActive || self.hudController.isVisible
        }

        hotkeyMonitor.shouldConsumeReturnKeyProvider = { [weak self] in
            guard let self else { return false }
            return self.hudController.isActionableForReturn
        }

        hotkeyMonitor.onDiagnosticKeyEvent = { [weak self] preview in
            self?.lastDetectedChordPreview = preview
        }

        hotkeyMonitor.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .doubaoNativeDown:
                self.handleDoubaoNativeDown()
            case .doubaoNativeUp:
                self.handleDoubaoNativeUp()
            case .armOneShotTranslation:
                self.armOneShotTranslation()
            case .voiceTranslateDown:
                self.handleVoiceKeyDown()
            case .voiceTranslateUp:
                self.handleVoiceKeyUp()
            case .switchLanguage:
                self.cyclePreset()
            case .selectionTranslate:
                self.handleSelectionTranslate()
            case .rescueTranslate:
                self.handleRescueTranslate()
            case .returnPressed:
                self.triggerImmediateNativeTranslateOrRescue()
            case .escapePressed:
                if self.isNativeInterceptActive || (self.hudController.isVisible && !self.stateMachine.state.isActiveSession) {
                    self.cancelNativeIntercept(hideHUD: true)
                } else {
                    self.dispatch(.cancelRequested)
                }
            }
        }

        hudController.onTextCommittedChange = { [weak self] text in
            self?.dispatch(.hudTextChanged(text))
        }

        hudController.onCancelRequested = { [weak self] in
            guard let self else { return }
            if self.isNativeInterceptActive || !self.stateMachine.state.isActiveSession {
                self.cancelNativeIntercept(hideHUD: true)
            } else {
                self.dispatch(.cancelRequested)
            }
        }

        hudController.onCopySourceRequested = { [weak self] source in
            self?.copyToClipboard(source)
        }

        hudController.onOpenSettingsRequested = { [weak self] in
            self?.onOpenSettingsRequested?()
        }

        hudController.onPrimaryActionRequested = { [weak self] _ in
            self?.triggerImmediateNativeTranslateOrRescue()
        }
    }

    func handleVoiceKeyDown() {
        switch config.voiceTriggerMode {
        case .interceptDoubaoNative:
            // Avoid accidental toggle if Karabiner just fired F19 one-shot in the last 300ms
            if let armed = oneShotArmedUntil, armed > Date() {
                return
            }
            setAutoTranslateEnabled(!config.isAutoTranslateEnabled)
        case .autoTriggerDoubao:
            dispatch(.startVoiceSession(autoTriggerDoubao: true))
        case .manualInHUD:
            if stateMachine.state.isActiveSession {
                dispatch(.cancelRequested)
            } else {
                dispatch(.startVoiceSession(autoTriggerDoubao: false))
            }
        }
    }

    func handleVoiceKeyUp() {
        if config.voiceTriggerMode == .autoTriggerDoubao {
            dispatch(.voiceKeyReleased)
        }
    }

    // MARK: - Rescue Fallback (⌥ + R): Never Lose a Dictated Sentence Again

    /// One-key rescue for WeChat / non-AX apps or whenever an automatic trigger didn't fire:
    /// 1. If a failed translation is waiting on HUD -> retry immediately.
    /// 2. Otherwise grab current selection if present; if nothing is selected, safely probe
    ///    the focused input box (Cmd+A -> Cmd+C -> RightArrow) and translate & replace in place!
    public func handleRescueTranslate() {
        if case .retry = hudController.currentPassiveActionMode {
            retryLastFailedTranslation()
            return
        }
        guard !isSelectionTranslating else { return }
        isSelectionTranslating = true

        let preset = config.activePreset
        let currentConfig = config
        let apiKey = loadAPIKey(for: currentConfig)
        let targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let targetAppName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "当前应用"

        Task { [weak self] in
            guard let self else { return }
            defer { self.isSelectionTranslating = false }

            // First check if user already highlighted a specific phrase
            let (selectedText, selectionSnapshot) = await self.pasteboardService.copyCurrentSelection()
            let trimmedSelected = selectedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let replaceEntireBox: Bool
            let sourceText: String

            if !trimmedSelected.isEmpty {
                sourceText = trimmedSelected
                replaceEntireBox = false
            } else if let fullText = await self.pasteboardService.probeAllTextSafely()?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !fullText.isEmpty {
                sourceText = fullText
                replaceEntireBox = true
            } else {
                self.toastController.show(message: "未检测到输入框文本，请将光标置于输入框内再按 \(currentConfig.rescueTranslateHotkey.displayString)", durationSeconds: 2.2)
                return
            }

            self.hudController.showPassiveBanner(
                preset: preset,
                status: "救场翻译中（\(targetAppName)）…",
                preview: sourceText,
                channelBadge: "一键救场",
                channelBadgeWarning: false,
                showWaveform: false,
                isSpinning: true,
                isError: false,
                actionMode: .none
            )

            let start = Date()
            do {
                let translated = try await self.translationClient.translate(
                    text: sourceText,
                    preset: preset,
                    config: currentConfig,
                    apiKey: apiKey,
                    onPartialText: { [weak self] partial in
                        Task { @MainActor in
                            self?.hudController.showPassiveBanner(
                                preset: preset,
                                status: "正在生成 \(preset.shortLabel) 译文…",
                                preview: partial,
                                channelBadge: "一键救场",
                                channelBadgeWarning: false,
                                showWaveform: false,
                                isSpinning: true,
                                isError: false,
                                actionMode: .none
                            )
                        }
                    }
                )
                let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
                self.recordHistory(
                    source: sourceText,
                    translated: translated,
                    error: nil,
                    translationLatencyMs: latencyMs,
                    captureChannelLabel: "一键救场"
                )
                self.lastDeliveredTranslation = translated
                self.lastDeliveredAt = Date()
                self.hudController.hide()

                let focusSame = (targetPID == nil || NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID)
                if !focusSame {
                    self.pasteboardService.copyPlainText(translated)
                    self.toastController.show(message: "✓ 已切换窗口，译文已复制（\(latencyMs) ms）", durationSeconds: 2.0)
                } else if replaceEntireBox {
                    await self.pasteboardService.replaceAllTextWithPaste(
                        translated,
                        shouldRestoreClipboard: currentConfig.restoreClipboardAfterPaste
                    )
                    SoundFeedback.play(.translated, enabled: currentConfig.enableSoundFeedback)
                    self.showToastIfEnabled("✓ 已救场替换为 \(preset.shortLabel)（\(latencyMs) ms）", durationSeconds: 1.3)
                } else {
                    self.pasteboardService.writeAndPaste(
                        translated,
                        restoreSnapshot: selectionSnapshot,
                        shouldRestoreClipboard: currentConfig.restoreClipboardAfterPaste
                    )
                    SoundFeedback.play(.translated, enabled: currentConfig.enableSoundFeedback)
                    self.showToastIfEnabled("✓ 已替换为 \(preset.shortLabel)（\(latencyMs) ms）", durationSeconds: 1.2)
                }
            } catch {
                if !replaceEntireBox {
                    self.pasteboardService.restoreSnapshot(selectionSnapshot)
                }
                self.recordHistory(source: sourceText, translated: nil, error: error.localizedDescription, captureChannelLabel: "一键救场")
                self.lastFailedContext = (
                    sourceText: sourceText,
                    targetAppPID: targetPID,
                    delta: nil,
                    element: nil,
                    usedCompatibleFullReplace: replaceEntireBox,
                    usedPasteUndo: false
                )
                SoundFeedback.play(.rescueNeeded, enabled: currentConfig.enableSoundFeedback)
                self.hudController.showPassiveBanner(
                    preset: preset,
                    status: error.localizedDescription,
                    preview: sourceText,
                    channelBadge: "可按 ↵ 重试",
                    channelBadgeWarning: true,
                    showWaveform: false,
                    isSpinning: false,
                    isError: true,
                    actionMode: .retry(sourceText: sourceText)
                )
            }
        }
    }

    // MARK: - Scheme A (Selection In-Place Translation + Read-Only Popup Card)

    func handleSelectionTranslate() {
        guard !isSelectionTranslating else { return }
        isSelectionTranslating = true

        let preset = config.activePreset
        let currentConfig = config
        let apiKey = loadAPIKey(for: currentConfig)
        let isEditable = accessibilityBridge.isFocusedElementEditable()
        let targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        Task { [weak self] in
            guard let self else { return }
            defer { self.isSelectionTranslating = false }

            let (copied, snapshot) = await self.pasteboardService.copyCurrentSelection()
            guard let source = copied?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !source.isEmpty else {
                self.toastController.show(message: "请先选中需要翻译的文本（或按 \(currentConfig.rescueTranslateHotkey.displayString) 翻译整个输入框）", durationSeconds: 2.0)
                return
            }

            self.toastController.show(message: "✨ 正在翻译（\(preset.shortLabel)）…", durationSeconds: 15)

            let start = Date()
            do {
                let translated = try await self.translationClient.translate(
                    text: source,
                    preset: preset,
                    config: currentConfig,
                    apiKey: apiKey
                )
                let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
                self.recordHistory(
                    source: source,
                    translated: translated,
                    error: nil,
                    translationLatencyMs: latencyMs,
                    captureChannelLabel: isEditable == false ? "划词弹窗" : "划词替换"
                )

                // If user selected text in a read-only area (web page / PDF / chat log),
                // show a non-activating result card instead of uselessly firing Cmd+V!
                if isEditable == false {
                    self.pasteboardService.restoreSnapshot(snapshot)
                    SoundFeedback.play(.translated, enabled: currentConfig.enableSoundFeedback)
                    self.hudController.showPassiveBanner(
                        preset: preset,
                        status: "划词译文（只读页面 · \(latencyMs) ms）",
                        preview: translated,
                        channelBadge: "只读预览",
                        channelBadgeWarning: false,
                        showWaveform: false,
                        isSpinning: false,
                        isError: false,
                        actionMode: .copyResult(translatedText: translated),
                        autoHideAfterSeconds: 8.0
                    )
                    return
                }

                let focusSame = (targetPID == nil || NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID)
                if focusSame {
                    self.pasteboardService.writeAndPaste(
                        translated,
                        restoreSnapshot: snapshot,
                        shouldRestoreClipboard: currentConfig.restoreClipboardAfterPaste
                    )
                    SoundFeedback.play(.translated, enabled: currentConfig.enableSoundFeedback)
                    self.showToastIfEnabled("✓ 已替换为 \(preset.shortLabel) 译文（\(latencyMs) ms）", durationSeconds: 1.1)
                } else {
                    self.pasteboardService.copyPlainText(translated)
                    self.showToastIfEnabled("✓ 已切换窗口，译文已复制（\(latencyMs) ms）", durationSeconds: 2.0, force: true)
                }
            } catch {
                self.pasteboardService.restoreSnapshot(snapshot)
                self.recordHistory(source: source, translated: nil, error: error.localizedDescription, captureChannelLabel: "划词翻译")
                self.toastController.show(message: "⚠ \(error.localizedDescription)", durationSeconds: 2.8)
            }
        }
    }

    // MARK: - State Machine Effect Runner

    func dispatch(_ event: BridgeEvent) {
        let effects = stateMachine.handle(event)
        for effect in effects {
            perform(effect)
        }
    }

    private func perform(_ effect: BridgeEffect) {
        switch effect {
        case .showHUDAndCaptureFocus:
            let frontmost = NSWorkspace.shared.frontmostApplication
            if frontmost?.bundleIdentifier != Bundle.main.bundleIdentifier {
                previousApp = frontmost
            }
            hudController.showAndFocus(preset: config.activePreset, state: stateMachine.state)

        case .triggerDoubaoStart:
            let doubaoCombo = config.doubaoNativeHotkey
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Self.hudFocusSettleDelayMs)) { [weak self] in
                guard let self, case .listening = self.stateMachine.state else { return }
                self.doubaoTrigger.pressStart(combo: doubaoCombo)
            }

        case .triggerDoubaoStop:
            doubaoTrigger.pressStop()

        case .scheduleCaptureDebounce(let sessionId):
            debounceWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.dispatch(.captureDebounceFired(sessionId: sessionId))
            }
            debounceWorkItem = item
            let delayMs = max(150, config.captureDebounceMs)
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: item)

        case .scheduleCaptureTimeout(let sessionId):
            timeoutWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.dispatch(.captureTimeoutFired(sessionId: sessionId))
            }
            timeoutWorkItem = item
            let timeout = max(2.0, config.captureTimeoutSeconds)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: item)

        case .cancelTimers:
            cancelAllTimers()

        case .requestTranslation(let sessionId, let text):
            activeTranslationTask?.cancel()
            let preset = config.activePreset
            let currentConfig = config
            let apiKey = loadAPIKey(for: currentConfig)

            activeTranslationTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let translated = try await self.translationClient.translate(
                        text: text,
                        preset: preset,
                        config: currentConfig,
                        apiKey: apiKey
                    )
                    guard !Task.isCancelled else { return }
                    self.dispatch(.translationSucceeded(sessionId: sessionId, translatedText: translated))
                } catch {
                    guard !Task.isCancelled else { return }
                    self.dispatch(.translationFailed(sessionId: sessionId, message: error.localizedDescription))
                }
            }

        case .hideHUDAndPaste(let sessionId, let text):
            hudController.hide()
            restoreFocusToPreviousApp()
            let shouldRestore = config.restoreClipboardAfterPaste
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Self.pasteFocusRestoreDelayMs)) { [weak self] in
                guard let self else { return }
                self.pasteboardService.writeAndPaste(text, shouldRestoreClipboard: shouldRestore)
                self.dispatch(.pasteCompleted(sessionId: sessionId))
            }

        case .hideHUDAndRestoreFocus:
            activeTranslationTask?.cancel()
            hudController.hide()
            restoreFocusToPreviousApp()

        case .recordHistory(let source, let translated, let error):
            recordHistory(source: source, translated: translated, error: error, captureChannelLabel: "中转胶囊")

        case .updateHUD:
            if hudController.isVisible {
                hudController.update(preset: config.activePreset, state: stateMachine.state)
            }
        }
    }

    func restoreFocusToPreviousApp() {
        if let app = previousApp {
            app.activate(options: [])
        } else {
            NSApp.hide(nil)
        }
    }

    func cancelAllTimers() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
    }
}
