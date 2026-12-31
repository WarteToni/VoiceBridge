import AppKit
import Combine
import Foundation
import VoiceBridgeCore

@MainActor
public final class VoiceBridgeCoordinator: ObservableObject {
    static let hudFocusSettleDelayMs = 60
    static let pasteFocusRestoreDelayMs = 120

    @Published public var config: AppConfig
    @Published public private(set) var history: [HistoryItem] = []
    @Published public private(set) var isAccessibilityGranted: Bool = PermissionManager.isAccessibilityGranted
    @Published public private(set) var isInputMonitoringGranted: Bool = PermissionManager.isInputMonitoringGranted
    @Published public private(set) var isMonitorRunning: Bool = false
    @Published public internal(set) var lastDetectedChordPreview: String = ""

    public var isHotkeyEngineReady: Bool {
        isAccessibilityGranted && isMonitorRunning
    }

    public var onMenuStateChanged: (() -> Void)?
    public var onOpenSettingsRequested: (() -> Void)?

    let configStore: AppConfigStore
    let keychainStore: any SecretStore
    let translationClient: TranslationClient
    let hotkeyMonitor: HotkeyMonitor
    let doubaoTrigger: DoubaoTrigger
    let pasteboardService: PasteboardService
    let accessibilityBridge: AccessibilityTextBridge
    let hudController: HUDPanelController
    let toastController: ToastPanelController

    var stateMachine = BridgeStateMachine()
    var historyStore = HistoryStore()
    var previousApp: NSRunningApplication?

    var debounceWorkItem: DispatchWorkItem?
    var timeoutWorkItem: DispatchWorkItem?
    var activeTranslationTask: Task<Void, Never>?
    var isSelectionTranslating = false

    // Native Doubao key intercept session state
    var nativeInterceptSessionId: UUID?
    var nativeBeforeSnapshot: FocusedTextSnapshot?
    var nativeTargetAppPID: pid_t?
    var nativeTargetAppName: String = "当前应用"
    var nativeTargetBundleID: String?
    var nativePressStartedAt: Date?
    var nativeInitialPasteCount: Int = 0
    var nativeInitialPasteText: String?
    var nativeInterceptTask: Task<Void, Never>?
    var oneShotArmedUntil: Date?
    var forceTranslateNowRequested = false
    var lastDeliveredTranslation: String?
    var lastDeliveredAt: Date?
    var lastFailedContext: (sourceText: String, targetAppPID: pid_t?, delta: TextInsertionDelta?, element: AXUIElement?, usedCompatibleFullReplace: Bool, usedPasteUndo: Bool)?

    private var permissionPollTimer: Timer?
    private var appActivationObserver: NSObjectProtocol?

    public init(
        configStore: AppConfigStore = AppConfigStore(),
        keychainStore: any SecretStore = KeychainStore(),
        translationClient: TranslationClient = TranslationClient()
    ) {
        self.configStore = configStore
        self.keychainStore = keychainStore
        self.translationClient = translationClient
        let loadedConfig = configStore.load()
        self.config = loadedConfig
        self.hotkeyMonitor = HotkeyMonitor(config: loadedConfig)
        self.doubaoTrigger = DoubaoTrigger()
        self.pasteboardService = PasteboardService()
        self.accessibilityBridge = AccessibilityTextBridge()
        self.hudController = HUDPanelController()
        self.toastController = ToastPanelController()

        wireCallbacks()
    }

    public func start() {
        startAppPrewarmingObserver()
        refreshPermissions()
        isMonitorRunning = hotkeyMonitor.start()
        updatePermissionPollingState()
        onMenuStateChanged?()
    }

    public func stop() {
        stopPermissionPolling()
        if let observer = appActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            appActivationObserver = nil
        }
        cancelAllTimers()
        activeTranslationTask?.cancel()
        nativeInterceptTask?.cancel()
        hotkeyMonitor.stop()
        isMonitorRunning = false
    }

    public func refreshPermissions() {
        isAccessibilityGranted = PermissionManager.isAccessibilityGranted
        isInputMonitoringGranted = PermissionManager.isInputMonitoringGranted
        if isAccessibilityGranted {
            if !hotkeyMonitor.isRunning {
                isMonitorRunning = hotkeyMonitor.start()
            } else {
                isMonitorRunning = true
            }
        } else {
            hotkeyMonitor.stop()
            isMonitorRunning = false
        }
        updatePermissionPollingState()
        onMenuStateChanged?()
    }

    private func updatePermissionPollingState() {
        if isHotkeyEngineReady {
            stopPermissionPolling()
        } else if permissionPollTimer == nil {
            permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshPermissions()
                }
            }
        }
    }

    private func stopPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
    }

    private func startAppPrewarmingObserver() {
        guard appActivationObserver == nil else { return }
        if let current = NSWorkspace.shared.frontmostApplication,
           current.bundleIdentifier != Bundle.main.bundleIdentifier {
            accessibilityBridge.prewarmApplication(pid: current.processIdentifier)
        }
        appActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            let pid = app.processIdentifier
            Task { @MainActor in
                self?.accessibilityBridge.prewarmApplication(pid: pid)
            }
        }
    }

    public func saveConfig(_ updated: AppConfig) {
        config = updated
        configStore.save(updated)
        hotkeyMonitor.updateConfig(updated)
        onMenuStateChanged?()
    }

    public func selectPreset(id: UUID) {
        var updated = config
        updated.activePresetId = id
        updated.isAutoTranslateEnabled = true
        saveConfig(updated)
        showToastIfEnabled("已切换：\(updated.activePreset.name)")
    }

    public func setAutoTranslateEnabled(_ enabled: Bool) {
        var updated = config
        updated.isAutoTranslateEnabled = enabled
        saveConfig(updated)
        showToastIfEnabled(enabled ? "已开启自动翻译（\(updated.activePreset.shortLabel)）" : "已切换为豆包直出中文")
    }

    public func cyclePreset() {
        var updated = config
        let next = updated.cycleNextPreset()
        saveConfig(updated)
        showToastIfEnabled("已切换：\(next.name)")
    }

    public func showToastIfEnabled(_ message: String, durationSeconds: Double = 1.4, force: Bool = false) {
        guard force || config.showToastNotifications else { return }
        toastController.show(message: message, durationSeconds: durationSeconds)
    }

    public func clearHistory() {
        historyStore.clear()
        history = []
        onMenuStateChanged?()
    }

    public func translatePreview(text: String) async throws -> (output: String, latencyMs: Int) {
        let start = Date()
        let apiKey = loadAPIKey(for: config)
        let output = try await translationClient.translate(
            text: text,
            preset: config.activePreset,
            config: config,
            apiKey: apiKey
        )
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
        recordHistory(
            source: text,
            translated: output,
            error: nil,
            translationLatencyMs: latencyMs,
            captureChannelLabel: "沙盒试译"
        )
        return (output, latencyMs)
    }

    public func loadAPIKey(for provider: APIProviderKind) -> String {
        keychainStore.loadSecret(for: KeychainStore.accountKey(for: provider)) ?? ""
    }

    /// Loads host-scoped API key first, automatically falling back to legacy provider-wide key
    /// so existing user configurations upgrade seamlessly without re-entering credentials.
    public func loadAPIKey(for config: AppConfig) -> String {
        let scoped = KeychainStore.accountKey(for: config.providerKind, baseURL: config.baseURL)
        if let value = keychainStore.loadSecret(for: scoped), !value.isEmpty {
            return value
        }
        return loadAPIKey(for: config.providerKind)
    }

    public func saveAPIKey(_ key: String, for provider: APIProviderKind) throws {
        try keychainStore.saveSecret(key, for: KeychainStore.accountKey(for: provider))
    }

    public func saveAPIKey(_ key: String, for config: AppConfig) throws {
        let scoped = KeychainStore.accountKey(for: config.providerKind, baseURL: config.baseURL)
        try keychainStore.saveSecret(key, for: scoped)
        // Keep legacy slot updated too when empty or matching, ensuring backward compatibility
        let legacy = KeychainStore.accountKey(for: config.providerKind)
        if legacy != scoped, (keychainStore.loadSecret(for: legacy)?.isEmpty ?? true) {
            try? keychainStore.saveSecret(key, for: legacy)
        }
    }

    public func testAPIConnection(config testConfig: AppConfig, apiKey: String) async throws -> (output: String, latencyMs: Int) {
        try await translationClient.testConnection(config: testConfig, apiKey: apiKey)
    }

    public func beginHotkeyRecording(modifierOnly: Bool, completion: @escaping (HotkeyCombo) -> Void) {
        if !hotkeyMonitor.isRunning {
            isMonitorRunning = hotkeyMonitor.start()
        }
        hotkeyMonitor.beginRecording(modifierOnly: modifierOnly, completion: completion)
    }

    public func cancelHotkeyRecording() {
        hotkeyMonitor.cancelRecording()
    }

    public func openManualHUDNow() {
        dispatch(.startVoiceSession(autoTriggerDoubao: false))
    }

    public func copyToClipboard(_ text: String) {
        pasteboardService.copyPlainText(text)
        toastController.show(message: "已复制到剪贴板", durationSeconds: 1.0)
    }

    public func translateClipboardText() {
        guard let text = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty else {
            toastController.show(message: "剪贴板中没有文本")
            return
        }
        let preset = config.activePreset
        let currentConfig = config
        let apiKey = loadAPIKey(for: currentConfig)
        toastController.show(message: "✨ 正在翻译剪贴板（\(preset.shortLabel)）…", durationSeconds: 10)

        Task {
            let start = Date()
            do {
                let translated = try await translationClient.translate(
                    text: text,
                    preset: preset,
                    config: currentConfig,
                    apiKey: apiKey
                )
                let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
                pasteboardService.copyPlainText(translated)
                recordHistory(
                    source: text,
                    translated: translated,
                    error: nil,
                    translationLatencyMs: latencyMs,
                    captureChannelLabel: "剪贴板"
                )
                toastController.show(message: "✓ 译文已写入剪贴板（\(latencyMs) ms）")
            } catch {
                recordHistory(source: text, translated: nil, error: error.localizedDescription, captureChannelLabel: "剪贴板")
                toastController.show(message: "⚠ \(error.localizedDescription)", durationSeconds: 2.5)
            }
        }
    }

    func recordHistory(
        source: String,
        translated: String?,
        error: String?,
        captureLatencyMs: Int? = nil,
        translationLatencyMs: Int? = nil,
        captureChannelLabel: String? = nil
    ) {
        let preset = config.activePreset
        historyStore.record(HistoryItem(
            presetName: preset.name,
            presetShortLabel: preset.shortLabel,
            sourceText: source,
            translatedText: translated,
            errorMessage: error,
            captureLatencyMs: captureLatencyMs,
            translationLatencyMs: translationLatencyMs,
            captureChannelLabel: captureChannelLabel
        ))
        history = historyStore.items
        onMenuStateChanged?()
    }

    func applyDemoPreviewState() {
        isAccessibilityGranted = true
        isInputMonitoringGranted = true
        isMonitorRunning = true
        lastDetectedChordPreview = "一键直译已触发（F19 → EN）"
        history = [
            HistoryItem(
                presetName: "中 ↔ 英（商务邮件）",
                presetShortLabel: "EN·Mail",
                sourceText: "明天下午三点方便发一份更新后的报价单给我吗？谢谢！",
                translatedText: "Could you please send me the updated quotation by 3:00 PM tomorrow? Thank you!",
                captureLatencyMs: 240,
                translationLatencyMs: 520,
                captureChannelLabel: "AX 精准"
            ),
            HistoryItem(
                presetName: "中 ↔ 德（正式 Sie）",
                presetShortLabel: "DE·Sie",
                sourceText: "感谢您的来信，我们下周二上午可以安排线上会议。",
                translatedText: "Vielen Dank für Ihre Nachricht. Wir können am nächsten Dienstagvormittag gerne ein Online-Meeting vereinbaren.",
                captureLatencyMs: 1120,
                translationLatencyMs: 610,
                captureChannelLabel: "兼容捕获"
            ),
            HistoryItem(
                presetName: "中 ↔ 英（自然）",
                presetShortLabel: "EN",
                sourceText: "这个方案整体没问题，我们下午同步一下细节。",
                translatedText: "This plan looks solid overall—let's sync on the details this afternoon.",
                captureLatencyMs: 210,
                translationLatencyMs: 430,
                captureChannelLabel: "剪贴板"
            )
        ]
    }
}
