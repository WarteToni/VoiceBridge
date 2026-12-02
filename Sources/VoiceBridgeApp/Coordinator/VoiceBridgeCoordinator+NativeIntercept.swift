import AppKit
import Foundation
import VoiceBridgeCore

extension VoiceBridgeCoordinator {
    var isNativeInterceptActive: Bool {
        nativeInterceptSessionId != nil
    }

    func armOneShotTranslation() {
        // Valid for 2 seconds so the immediately following Karabiner-synthesized Right⌘+Right⌥ picks it up
        oneShotArmedUntil = Date().addingTimeInterval(2.0)
        lastDetectedChordPreview = "一键直译已触发（F19 → \(config.activePreset.shortLabel)）"
    }

    func handleDoubaoNativeDown() {
        let isOneShotArmed: Bool
        if let until = oneShotArmedUntil, until > Date() {
            isOneShotArmed = true
            oneShotArmedUntil = nil
        } else {
            isOneShotArmed = false
            oneShotArmedUntil = nil
        }

        let shouldTranslateViaSwitch = (config.voiceTriggerMode == .interceptDoubaoNative && config.isAutoTranslateEnabled)
        guard (isOneShotArmed || shouldTranslateViaSwitch),
              !stateMachine.state.isActiveSession else {
            return
        }

        cancelNativeIntercept(hideHUD: false)

        let sessionId = UUID()
        nativeInterceptSessionId = sessionId
        nativeBeforeSnapshot = accessibilityBridge.captureFocusedSnapshot()
        nativeInitialPasteCount = NSPasteboard.general.changeCount
        nativeInitialPasteText = NSPasteboard.general.string(forType: .string)

        hudController.showPassiveBanner(
            preset: config.activePreset,
            status: "正在听你用豆包说话 · 松手整理后自动翻译",
            preview: "",
            showWaveform: true,
            isSpinning: false,
            isError: false
        )
    }

    func handleDoubaoNativeUp() {
        guard let sessionId = nativeInterceptSessionId else { return }

        hudController.showPassiveBanner(
            preset: config.activePreset,
            status: "等待豆包整理上屏…",
            preview: "",
            showWaveform: true,
            isSpinning: true,
            isError: false
        )

        let beforeSnapshot = nativeBeforeSnapshot
        let initialPasteCount = nativeInitialPasteCount
        let initialPasteText = nativeInitialPasteText
        let debounceSeconds = max(0.30, Double(config.captureDebounceMs) / 1000.0)
        let maxWaitSeconds = max(4.0, config.captureTimeoutSeconds)
        let currentPreset = config.activePreset
        let currentConfig = config

        nativeInterceptTask?.cancel()
        nativeInterceptTask = Task { [weak self] in
            guard let self else { return }
            await self.runNativeCaptureAndReplace(
                sessionId: sessionId,
                beforeSnapshot: beforeSnapshot,
                initialPasteCount: initialPasteCount,
                initialPasteText: initialPasteText,
                debounceSeconds: debounceSeconds,
                maxWaitSeconds: maxWaitSeconds,
                preset: currentPreset,
                config: currentConfig
            )
        }
    }

    func cancelNativeIntercept(hideHUD: Bool = true) {
        nativeInterceptTask?.cancel()
        nativeInterceptTask = nil
        nativeInterceptSessionId = nil
        nativeBeforeSnapshot = nil
        if hideHUD {
            hudController.hide()
        }
    }

    private func runNativeCaptureAndReplace(
        sessionId: UUID,
        beforeSnapshot: FocusedTextSnapshot?,
        initialPasteCount: Int,
        initialPasteText: String?,
        debounceSeconds: Double,
        maxWaitSeconds: Double,
        preset: TranslationPreset,
        config: AppConfig
    ) async {
        let startTime = Date()
        var lastPasteCount = initialPasteCount
        var latestDelta: TextInsertionDelta?
        var latestElement: AXUIElement?
        var latestPasteText: String?
        var lastChangeAt: Date?

        while !Task.isCancelled && nativeInterceptSessionId == sessionId {
            // Channel B: Accessibility text diff (covers insertText and paste commits in AX apps)
            if let before = beforeSnapshot,
               let latest = accessibilityBridge.readLatestText(matching: before) {
                if let delta = TextDiffEngine.computeInsertion(
                    before: before.text,
                    after: latest.text,
                    preferredInsertionUTF16Offset: before.selectedRange?.location
                ) {
                    if delta.insertedText != latestDelta?.insertedText {
                        latestDelta = delta
                        latestElement = latest.element
                        lastChangeAt = Date()
                        hudController.showPassiveBanner(
                            preset: preset,
                            status: "已捕获豆包内容，等待整理稳定…",
                            preview: delta.insertedText,
                            showWaveform: false,
                            isSpinning: true,
                            isError: false
                        )
                    }
                }
            }

            // Channel A: Pasteboard observation (covers Doubao's Cmd+V commit path)
            let currentPasteCount = NSPasteboard.general.changeCount
            if currentPasteCount != lastPasteCount {
                lastPasteCount = currentPasteCount
                if let text = NSPasteboard.general.string(forType: .string)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !text.isEmpty,
                   text != initialPasteText?.trimmingCharacters(in: .whitespacesAndNewlines),
                   text != latestPasteText {
                    latestPasteText = text
                    lastChangeAt = Date()
                    if latestDelta == nil {
                        hudController.showPassiveBanner(
                            preset: preset,
                            status: "已捕获豆包整理内容…",
                            preview: text,
                            showWaveform: false,
                            isSpinning: true,
                            isError: false
                        )
                    }
                }
            }

            // Stability check: translate once Doubao finishes organizing and stops changing text
            if let changedAt = lastChangeAt,
               Date().timeIntervalSince(changedAt) >= debounceSeconds {
                break
            }

            if Date().timeIntervalSince(startTime) >= maxWaitSeconds {
                break
            }

            try? await Task.sleep(nanoseconds: 60_000_000)
        }

        guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }

        let capturedText = (latestDelta?.insertedText ?? latestPasteText)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !capturedText.isEmpty else {
            cancelNativeIntercept(hideHUD: true)
            return
        }

        hudController.showPassiveBanner(
            preset: preset,
            status: "正在翻译为 \(preset.name)…",
            preview: capturedText,
            showWaveform: false,
            isSpinning: true,
            isError: false
        )

        let apiKey = loadAPIKey(for: config.providerKind)
        do {
            let translated = try await translationClient.translate(
                text: capturedText,
                preset: preset,
                config: config,
                apiKey: apiKey
            )

            guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }
            recordHistory(source: capturedText, translated: translated, error: nil)

            var replacedInPlace = false

            // Tier 1: Exact UTF-16 AX range selection + Cmd+V paste
            if let delta = latestDelta, let element = latestElement {
                if accessibilityBridge.selectUTF16Range(
                    location: delta.utf16Location,
                    length: delta.utf16Length,
                    in: element
                ) {
                    try? await Task.sleep(nanoseconds: 25_000_000)
                    pasteboardService.writeAndPaste(
                        translated,
                        shouldRestoreClipboard: config.restoreClipboardAfterPaste
                    )
                    replacedInPlace = true
                }
            }

            // Tier 2: Doubao committed via Cmd+V in non-AX app -> Cmd+Z undo + Cmd+V paste
            if !replacedInPlace && latestPasteText != nil {
                pasteboardService.sendUndoCommand()
                try? await Task.sleep(nanoseconds: 75_000_000)
                pasteboardService.writeAndPaste(
                    translated,
                    shouldRestoreClipboard: config.restoreClipboardAfterPaste
                )
                replacedInPlace = true
            }

            cancelNativeIntercept(hideHUD: true)

            if replacedInPlace {
                showToastIfEnabled("✓ 已替换为 \(preset.shortLabel) 译文", durationSeconds: 1.1)
            } else {
                pasteboardService.copyPlainText(translated)
                showToastIfEnabled("✓ 译文已复制（当前软件请按 ⌘V 粘贴）", durationSeconds: 2.2, force: true)
            }
        } catch {
            guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }
            recordHistory(source: capturedText, translated: nil, error: error.localizedDescription)
            hudController.showPassiveBanner(
                preset: preset,
                status: error.localizedDescription,
                preview: capturedText,
                showWaveform: false,
                isSpinning: false,
                isError: true
            )
            nativeInterceptSessionId = nil
        }
    }
}
