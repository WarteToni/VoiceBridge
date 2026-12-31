import AppKit
import Foundation
import VoiceBridgeCore

extension VoiceBridgeCoordinator {
    var isNativeInterceptActive: Bool {
        nativeInterceptSessionId != nil
    }

    func armOneShotTranslation() {
        // Valid for 2.5 seconds so the accompanying Karabiner-synthesized Right⌘+Right⌥ picks it up
        oneShotArmedUntil = Date().addingTimeInterval(2.5)
        lastDetectedChordPreview = "一键直译已触发（F19 → \(config.activePreset.shortLabel)）"

        // Race-condition guard: if flagsChanged (Right⌘+Right⌥) arrived a few milliseconds
        // BEFORE F19 on the main queue, retroactively arm the currently held voice session!
        if hotkeyMonitor.isDoubaoNativeHeld && nativeInterceptSessionId == nil {
            handleDoubaoNativeDown()
        }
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
        forceTranslateNowRequested = false
        nativePressStartedAt = Date()

        let frontApp = NSWorkspace.shared.frontmostApplication
        nativeTargetAppPID = frontApp?.processIdentifier
        nativeTargetAppName = frontApp?.localizedName ?? "当前应用"
        nativeTargetBundleID = frontApp?.bundleIdentifier

        let snapshot = accessibilityBridge.captureFocusedSnapshot()
        let isKnownCompatibleOnly = accessibilityBridge.isKnownCompatibleOnlyApp(bundleIdentifier: nativeTargetBundleID)
        nativeBeforeSnapshot = isKnownCompatibleOnly ? nil : snapshot
        nativeInitialPasteCount = NSPasteboard.general.changeCount
        nativeInitialPasteText = NSPasteboard.general.string(forType: .string)

        // Hide TCP/TLS handshake behind speech time
        translationClient.preconnect(config: config)
        SoundFeedback.play(.listenStart, enabled: config.enableSoundFeedback)

        let usesCompatibleMode = (nativeBeforeSnapshot == nil)
        let badge = usesCompatibleMode ? "兼容模式 · \(nativeTargetAppName)" : "精准捕获"
        let placeholder = usesCompatibleMode
            ? "当前应用使用兼容模式，松手等待豆包上屏后将自动识别翻译（也可按 ↵ 立即救场）…"
            : "按住豆包原键说完后，整理好的中文将自动替换为译文…"

        hudController.showPassiveBanner(
            preset: config.activePreset,
            status: "正在听你用豆包说话 · 松手后自动翻译",
            preview: "",
            placeholder: placeholder,
            channelBadge: badge,
            channelBadgeWarning: usesCompatibleMode,
            showWaveform: true,
            isSpinning: false,
            isError: false,
            actionMode: .none
        )
    }

    func handleDoubaoNativeUp() {
        guard let sessionId = nativeInterceptSessionId else { return }

        let pressDuration = nativePressStartedAt.map { Date().timeIntervalSince($0) } ?? 0.8
        let beforeSnapshot = nativeBeforeSnapshot
        let targetAppPID = nativeTargetAppPID
        let targetAppName = nativeTargetAppName
        let initialPasteCount = nativeInitialPasteCount
        let initialPasteText = nativeInitialPasteText
        let maxWaitSeconds = max(4.5, config.captureTimeoutSeconds)
        let currentPreset = config.activePreset
        let currentConfig = config
        let usesCompatibleMode = (beforeSnapshot == nil)
        let badge = usesCompatibleMode ? "兼容模式 · \(targetAppName)" : "精准捕获"

        hudController.showPassiveBanner(
            preset: currentPreset,
            status: usesCompatibleMode ? "等待豆包上屏至 \(targetAppName)…" : "等待豆包整理上屏…",
            preview: "",
            placeholder: usesCompatibleMode
                ? "豆包上屏后自动捕获翻译；若文字已上屏可直接按 ↵ 立即触发…"
                : "正在监听豆包整理完成…",
            channelBadge: badge,
            channelBadgeWarning: usesCompatibleMode,
            showWaveform: true,
            isSpinning: true,
            isError: false,
            actionMode: usesCompatibleMode ? .rescueInput : .none
        )

        nativeInterceptTask?.cancel()
        nativeInterceptTask = Task { [weak self] in
            guard let self else { return }
            await self.runNativeCaptureAndReplace(
                sessionId: sessionId,
                beforeSnapshot: beforeSnapshot,
                targetAppPID: targetAppPID,
                targetAppName: targetAppName,
                pressDuration: pressDuration,
                initialPasteCount: initialPasteCount,
                initialPasteText: initialPasteText,
                maxWaitSeconds: maxWaitSeconds,
                preset: currentPreset,
                config: currentConfig
            )
        }
    }

    func triggerImmediateNativeTranslateOrRescue() {
        if nativeInterceptSessionId != nil {
            forceTranslateNowRequested = true
            return
        }
        switch hudController.currentPassiveActionMode {
        case .retry:
            retryLastFailedTranslation()
        case .rescueInput:
            handleRescueTranslate()
        case .copyResult(let translated):
            copyToClipboard(translated)
            hudController.hide()
        case .translateNow:
            forceTranslateNowRequested = true
        case .none:
            break
        }
    }

    func cancelNativeIntercept(hideHUD: Bool = true) {
        nativeInterceptTask?.cancel()
        nativeInterceptTask = nil
        nativeInterceptSessionId = nil
        nativeBeforeSnapshot = nil
        forceTranslateNowRequested = false
        if hideHUD {
            hudController.hide()
        }
    }

    // MARK: - Multi-Channel Capture + Streaming Translation + Safe Replacement

    private func runNativeCaptureAndReplace(
        sessionId: UUID,
        beforeSnapshot: FocusedTextSnapshot?,
        targetAppPID: pid_t?,
        targetAppName: String,
        pressDuration: TimeInterval,
        initialPasteCount: Int,
        initialPasteText: String?,
        maxWaitSeconds: Double,
        preset: TranslationPreset,
        config: AppConfig
    ) async {
        let captureStart = Date()
        var lastPasteCount = initialPasteCount
        var latestDelta: TextInsertionDelta?
        var latestElement: AXUIElement?
        var latestPasteText: String?
        var latestFallbackFullText: String?
        var activeChannel: CaptureChannelKind = .accessibilityDiff
        var lastChangeAt: Date?
        var compatibleProbeCount = 0
        var lateBaselineText: String?

        let usesCompatibleMode = (beforeSnapshot == nil)
        let badge = usesCompatibleMode ? "兼容模式 · \(targetAppName)" : "精准捕获"

        while !Task.isCancelled && nativeInterceptSessionId == sessionId {
            let elapsed = Date().timeIntervalSince(captureStart)

            // Channel B: Accessibility text diff (supports appending, mid-insert, and shorter selection replacement)
            if let before = beforeSnapshot,
               let latest = accessibilityBridge.readLatestText(matching: before) {
                if let delta = TextDiffEngine.computeInsertion(
                    before: before.text,
                    after: latest.text,
                    preferredInsertionUTF16Offset: before.selectedRange?.location,
                    selectedUTF16Length: before.selectedRange?.length ?? 0
                ) {
                    if delta.insertedText != latestDelta?.insertedText {
                        latestDelta = delta
                        latestElement = latest.element
                        activeChannel = .accessibilityDiff
                        lastChangeAt = Date()
                        hudController.showPassiveBanner(
                            preset: preset,
                            status: "已捕获豆包内容，等待整理稳定…",
                            preview: delta.insertedText,
                            channelBadge: "精准捕获",
                            channelBadgeWarning: false,
                            showWaveform: false,
                            isSpinning: true,
                            isError: false,
                            actionMode: .translateNow
                        )
                    }
                }
            } else if beforeSnapshot == nil,
                      let pid = targetAppPID,
                      !accessibilityBridge.isKnownCompatibleOnlyApp(bundleIdentifier: nativeTargetBundleID),
                      let current = accessibilityBridge.readCurrentText(for: pid) {
                // Late AX wakeup recovery (cold Chromium/Electron window)
                if let baseline = lateBaselineText {
                    if let delta = TextDiffEngine.computeInsertion(before: baseline, after: current.text) {
                        if delta.insertedText != latestDelta?.insertedText {
                            latestDelta = delta
                            latestElement = current.element
                            activeChannel = .accessibilityDiff
                            lastChangeAt = Date()
                            hudController.showPassiveBanner(
                                preset: preset,
                                status: "已捕获豆包内容，等待整理稳定…",
                                preview: delta.insertedText,
                                channelBadge: "精准捕获",
                                channelBadgeWarning: false,
                                showWaveform: false,
                                isSpinning: true,
                                isError: false,
                                actionMode: .translateNow
                            )
                        }
                    }
                } else {
                    lateBaselineText = current.text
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
                    if latestDelta == nil {
                        activeChannel = .pasteboardCommit
                        hudController.showPassiveBanner(
                            preset: preset,
                            status: "已捕获豆包整理内容…",
                            preview: text,
                            channelBadge: "剪贴板捕获",
                            channelBadgeWarning: false,
                            showWaveform: false,
                            isSpinning: true,
                            isError: false,
                            actionMode: .translateNow
                        )
                    }
                    lastChangeAt = Date()
                }
            }

            // Channel C: Compatible fallback probe for WeChat 4.x / Qt / custom editors where AXValue is unavailable
            // and Doubao commits via IMK insertText (never touching the pasteboard).
            // Probes early (0.72s) for near-instant short sentences, then 1.45s & 2.35s for longer polished paragraphs.
            let shouldRunCompatibleProbe = config.enableCompatibleAppFallback
                && latestDelta == nil
                && latestPasteText == nil
                && latestFallbackFullText == nil
                && (beforeSnapshot == nil || elapsed >= 1.8)
                && (pressDuration >= 0.28 || forceTranslateNowRequested)
                && isFrontmostAppMatching(targetAppPID)
                && (
                    forceTranslateNowRequested
                    || (compatibleProbeCount == 0 && elapsed >= 0.72)
                    || (compatibleProbeCount == 1 && elapsed >= 1.45)
                    || (compatibleProbeCount == 2 && elapsed >= 2.35)
                )

            if shouldRunCompatibleProbe {
                compatibleProbeCount += 1
                if let firstProbed = await pasteboardService.probeAllTextSafely()?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !firstProbed.isEmpty,
                   !isRecentlyDeliveredTranslation(firstProbed) {
                    var finalProbed = firstProbed
                    // Brief 200ms confirmation so we catch Doubao's final polished text without feeling slow
                    if !forceTranslateNowRequested && isFrontmostAppMatching(targetAppPID) {
                        try? await Task.sleep(nanoseconds: 200_000_000)
                        if let confirmProbed = await pasteboardService.probeAllTextSafely()?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !confirmProbed.isEmpty,
                           !isRecentlyDeliveredTranslation(confirmProbed) {
                            finalProbed = confirmProbed
                        }
                    }
                    latestFallbackFullText = finalProbed
                    activeChannel = .compatibleFallback
                    lastChangeAt = Date()
                    hudController.showPassiveBanner(
                        preset: preset,
                        status: "已捕获 \(targetAppName) 文本，立即翻译…",
                        preview: finalProbed,
                        channelBadge: "兼容捕获 · \(targetAppName)",
                        channelBadgeWarning: true,
                        showWaveform: false,
                        isSpinning: true,
                        isError: false,
                        actionMode: .translateNow
                    )
                    break
                }
            }

            // Immediate trigger requested via Return key or HUD button
            if forceTranslateNowRequested,
               (latestDelta != nil || latestPasteText != nil || latestFallbackFullText != nil) {
                break
            }

            // Adaptive stability check
            if let changedAt = lastChangeAt {
                let currentLen = (latestDelta?.insertedText ?? latestPasteText ?? latestFallbackFullText ?? "").count
                let requiredDebounce = TextDiffEngine.computeAdaptiveDebounceSeconds(
                    channel: activeChannel,
                    textLength: currentLen,
                    baseDebounceMs: config.captureDebounceMs,
                    adaptiveEnabled: config.adaptiveDebounceEnabled
                )
                if Date().timeIntervalSince(changedAt) >= requiredDebounce {
                    break
                }
            }

            if elapsed >= maxWaitSeconds {
                break
            }

            try? await Task.sleep(nanoseconds: 40_000_000)
        }

        guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }

        let captureLatencyMs = Int(Date().timeIntervalSince(captureStart) * 1000)
        let capturedText = (latestDelta?.insertedText ?? latestPasteText ?? latestFallbackFullText)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !capturedText.isEmpty else {
            // Never fail silently! Show clear rescue banner with one-key recovery.
            nativeInterceptSessionId = nil
            nativeBeforeSnapshot = nil
            forceTranslateNowRequested = false
            SoundFeedback.play(.rescueNeeded, enabled: config.enableSoundFeedback)
            hudController.showPassiveBanner(
                preset: preset,
                status: "未检测到豆包上屏文字（\(targetAppName)）",
                preview: "",
                placeholder: "如文字已在输入框内：按 ↵ 立即强抓当前框翻译，或随时按 \(config.rescueTranslateHotkey.displayString) 救场",
                channelBadge: badge,
                channelBadgeWarning: true,
                showWaveform: false,
                isSpinning: false,
                isError: true,
                actionMode: .rescueInput,
                autoHideAfterSeconds: 5.0
            )
            return
        }

        await executeTranslationAndReplace(
            sessionId: sessionId,
            capturedText: capturedText,
            captureLatencyMs: captureLatencyMs,
            channel: activeChannel,
            targetAppPID: targetAppPID,
            targetAppName: targetAppName,
            latestDelta: latestDelta,
            latestElement: latestElement,
            usedCompatibleFullReplace: latestFallbackFullText != nil && latestDelta == nil,
            usedPasteUndo: latestPasteText != nil && latestDelta == nil,
            preset: preset,
            config: config
        )
    }

    func executeTranslationAndReplace(
        sessionId: UUID,
        capturedText: String,
        captureLatencyMs: Int?,
        channel: CaptureChannelKind,
        targetAppPID: pid_t?,
        targetAppName: String,
        latestDelta: TextInsertionDelta?,
        latestElement: AXUIElement?,
        usedCompatibleFullReplace: Bool,
        usedPasteUndo: Bool,
        preset: TranslationPreset,
        config: AppConfig
    ) async {
        hudController.showPassiveBanner(
            preset: preset,
            status: "正在翻译为 \(preset.name)…",
            preview: capturedText,
            channelBadge: channel.rawValue,
            channelBadgeWarning: channel == .compatibleFallback,
            showWaveform: false,
            isSpinning: true,
            isError: false,
            actionMode: .none
        )

        let apiKey = loadAPIKey(for: config)
        let translateStart = Date()

        do {
            let translated = try await translationClient.translate(
                text: capturedText,
                preset: preset,
                config: config,
                apiKey: apiKey,
                onPartialText: { [weak self] partial in
                    Task { @MainActor in
                        guard let self, self.nativeInterceptSessionId == sessionId else { return }
                        self.hudController.showPassiveBanner(
                            preset: preset,
                            status: "正在生成 \(preset.shortLabel) 译文…",
                            preview: partial,
                            channelBadge: channel.rawValue,
                            channelBadgeWarning: channel == .compatibleFallback,
                            showWaveform: false,
                            isSpinning: true,
                            isError: false,
                            actionMode: .none
                        )
                    }
                }
            )

            guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }
            let translationLatencyMs = Int(Date().timeIntervalSince(translateStart) * 1000)

            recordHistory(
                source: capturedText,
                translated: translated,
                error: nil,
                captureLatencyMs: captureLatencyMs,
                translationLatencyMs: translationLatencyMs,
                captureChannelLabel: channel.rawValue
            )
            lastFailedContext = nil
            lastDeliveredTranslation = translated
            lastDeliveredAt = Date()

            let focusUnchanged = isFrontmostAppMatching(targetAppPID)
            var replacedInPlace = false

            if focusUnchanged {
                // Tier 1: Exact UTF-16 AX range selection -> try zero-clipboard direct AX write first, then Cmd+V
                if let delta = latestDelta, let element = latestElement {
                    if accessibilityBridge.selectUTF16Range(
                        location: delta.utf16Location,
                        length: delta.utf16Length,
                        in: element
                    ) {
                        if accessibilityBridge.replaceSelectionDirectly(in: element, with: translated) {
                            replacedInPlace = true
                        } else {
                            try? await Task.sleep(nanoseconds: 20_000_000)
                            pasteboardService.writeAndPaste(
                                translated,
                                shouldRestoreClipboard: config.restoreClipboardAfterPaste
                            )
                            replacedInPlace = true
                        }
                    }
                }

                // Tier 2: Compatible full-box capture (WeChat 4.x / Qt) -> Cmd+A + Cmd+V
                if !replacedInPlace && usedCompatibleFullReplace {
                    await pasteboardService.replaceAllTextWithPaste(
                        translated,
                        shouldRestoreClipboard: config.restoreClipboardAfterPaste
                    )
                    replacedInPlace = true
                }

                // Tier 3: Doubao committed via Cmd+V in non-AX app -> Cmd+Z undo + Cmd+V paste
                if !replacedInPlace && usedPasteUndo {
                    pasteboardService.sendUndoCommand()
                    try? await Task.sleep(nanoseconds: 70_000_000)
                    pasteboardService.writeAndPaste(
                        translated,
                        shouldRestoreClipboard: config.restoreClipboardAfterPaste
                    )
                    replacedInPlace = true
                }
            }

            cancelNativeIntercept(hideHUD: true)
            SoundFeedback.play(.translated, enabled: config.enableSoundFeedback)

            let speedTag = "\(translationLatencyMs) ms"
            if replacedInPlace {
                showToastIfEnabled("✓ 已替换为 \(preset.shortLabel) 译文（\(speedTag)）", durationSeconds: 1.2)
            } else if !focusUnchanged {
                pasteboardService.copyPlainText(translated)
                showToastIfEnabled("✓ 已切换窗口，译文已复制（按 ⌘V 粘贴 · \(speedTag)）", durationSeconds: 2.2, force: true)
            } else {
                pasteboardService.copyPlainText(translated)
                showToastIfEnabled("✓ 译文已复制（\(targetAppName)请按 ⌘V 粘贴 · \(speedTag)）", durationSeconds: 2.2, force: true)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, nativeInterceptSessionId == sessionId else { return }
            recordHistory(
                source: capturedText,
                translated: nil,
                error: error.localizedDescription,
                captureLatencyMs: captureLatencyMs,
                captureChannelLabel: channel.rawValue
            )
            lastFailedContext = (
                sourceText: capturedText,
                targetAppPID: targetAppPID,
                delta: latestDelta,
                element: latestElement,
                usedCompatibleFullReplace: usedCompatibleFullReplace,
                usedPasteUndo: usedPasteUndo
            )
            SoundFeedback.play(.rescueNeeded, enabled: config.enableSoundFeedback)
            hudController.showPassiveBanner(
                preset: preset,
                status: error.localizedDescription,
                preview: capturedText,
                channelBadge: "可按 ↵ 重试",
                channelBadgeWarning: true,
                showWaveform: false,
                isSpinning: false,
                isError: true,
                actionMode: .retry(sourceText: capturedText)
            )
            nativeInterceptSessionId = nil
        }
    }

    func retryLastFailedTranslation() {
        guard let ctx = lastFailedContext else { return }
        let sessionId = UUID()
        nativeInterceptSessionId = sessionId
        let preset = config.activePreset
        let currentConfig = config
        let appName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "当前应用"

        nativeInterceptTask?.cancel()
        nativeInterceptTask = Task { [weak self] in
            guard let self else { return }
            await self.executeTranslationAndReplace(
                sessionId: sessionId,
                capturedText: ctx.sourceText,
                captureLatencyMs: nil,
                channel: ctx.usedCompatibleFullReplace ? .compatibleFallback : (ctx.delta != nil ? .accessibilityDiff : .pasteboardCommit),
                targetAppPID: ctx.targetAppPID,
                targetAppName: appName,
                latestDelta: ctx.delta,
                latestElement: ctx.element,
                usedCompatibleFullReplace: ctx.usedCompatibleFullReplace,
                usedPasteUndo: ctx.usedPasteUndo,
                preset: preset,
                config: currentConfig
            )
        }
    }

    private func isFrontmostAppMatching(_ expectedPID: pid_t?) -> Bool {
        guard let expectedPID else { return true }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == expectedPID
    }

    private func isRecentlyDeliveredTranslation(_ candidate: String) -> Bool {
        guard let last = lastDeliveredTranslation,
              let at = lastDeliveredAt,
              Date().timeIntervalSince(at) < 20.0 else {
            return false
        }
        return candidate == last.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
