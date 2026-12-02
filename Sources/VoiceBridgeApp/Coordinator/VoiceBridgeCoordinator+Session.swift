import AppKit
import Foundation
import VoiceBridgeCore

extension VoiceBridgeCoordinator {
    func wireCallbacks() {
        hotkeyMonitor.isHUDActiveProvider = { [weak self] in
            guard let self else { return false }
            return self.stateMachine.state.isActiveSession || self.isNativeInterceptActive || self.hudController.isVisible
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
    }

    func handleVoiceKeyDown() {
        switch config.voiceTriggerMode {
        case .interceptDoubaoNative:
            // In native intercept mode, pressing the secondary shortcut toggles auto-translate ON/OFF cleanly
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

    // MARK: - Scheme A (Selection In-Place Translation)

    func handleSelectionTranslate() {
        guard !isSelectionTranslating else { return }
        isSelectionTranslating = true

        let preset = config.activePreset
        let currentConfig = config
        let apiKey = loadAPIKey(for: currentConfig.providerKind)

        Task { [weak self] in
            guard let self else { return }
            defer { self.isSelectionTranslating = false }

            let (copied, snapshot) = await self.pasteboardService.copyCurrentSelection()
            guard let source = copied?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !source.isEmpty else {
                self.toastController.show(message: "请先选中需要翻译的文本")
                return
            }

            self.toastController.show(message: "✨ 正在翻译（\(preset.shortLabel)）…", durationSeconds: 15)

            do {
                let translated = try await self.translationClient.translate(
                    text: source,
                    preset: preset,
                    config: currentConfig,
                    apiKey: apiKey
                )
                self.recordHistory(source: source, translated: translated, error: nil)
                self.pasteboardService.writeAndPaste(
                    translated,
                    restoreSnapshot: snapshot,
                    shouldRestoreClipboard: currentConfig.restoreClipboardAfterPaste
                )
                self.showToastIfEnabled("✓ 已替换为 \(preset.shortLabel) 译文", durationSeconds: 1.0)
            } catch {
                self.pasteboardService.restoreSnapshot(snapshot)
                self.recordHistory(source: source, translated: nil, error: error.localizedDescription)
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
            let apiKey = loadAPIKey(for: currentConfig.providerKind)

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
            recordHistory(source: source, translated: translated, error: error)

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
