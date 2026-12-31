import Foundation

public enum APIProviderKind: String, Codable, CaseIterable, Sendable {
    case openAICompatible
    case geminiNative

    public var displayName: String {
        switch self {
        case .openAICompatible: return "OpenAI 兼容接口"
        case .geminiNative: return "Gemini 原生接口"
        }
    }
}

public struct ProviderTemplate: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let kind: APIProviderKind
    public let baseURL: String
    public let defaultModel: String

    public init(
        id: String,
        name: String,
        kind: APIProviderKind,
        baseURL: String,
        defaultModel: String
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.defaultModel = defaultModel
    }

    public static let all: [ProviderTemplate] = [
        ProviderTemplate(
            id: "zhipu-glm",
            name: "智谱 GLM（BigModel）",
            kind: .openAICompatible,
            baseURL: "https://open.bigmodel.cn/api/paas/v4",
            defaultModel: "glm-4.5-flash"
        ),
        ProviderTemplate(
            id: "deepseek",
            name: "DeepSeek",
            kind: .openAICompatible,
            baseURL: "https://api.deepseek.com/v1",
            defaultModel: "deepseek-chat"
        ),
        ProviderTemplate(
            id: "doubao-ark",
            name: "火山方舟（豆包）",
            kind: .openAICompatible,
            baseURL: "https://ark.cn-beijing.volces.com/api/v3",
            defaultModel: "doubao-1-5-lite-32k-250115"
        ),
        ProviderTemplate(
            id: "openai",
            name: "OpenAI",
            kind: .openAICompatible,
            baseURL: "https://api.openai.com/v1",
            defaultModel: "gpt-4o-mini"
        ),
        ProviderTemplate(
            id: "gemini",
            name: "Google Gemini",
            kind: .geminiNative,
            baseURL: "https://generativelanguage.googleapis.com",
            defaultModel: "gemini-2.5-flash"
        )
    ]
}

public enum VoiceTriggerMode: String, Codable, CaseIterable, Sendable {
    case interceptDoubaoNative
    case manualInHUD
    case autoTriggerDoubao

    public var displayName: String {
        switch self {
        case .interceptDoubaoNative:
            return "直接按豆包原键说话，自动原地翻译替换（推荐）"
        case .manualInHUD:
            return "短按翻译键弹出胶囊，手动按豆包原键说话"
        case .autoTriggerDoubao:
            return "按住独立翻译键后台代触发豆包"
        }
    }
}

public struct AppConfig: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2
    public static let defaultCaptureDebounceMs = 680
    public static let defaultCaptureTimeoutSeconds = 8.0
    public static let defaultRequestTimeoutSeconds = 15.0

    public var schemaVersion: Int
    public var isAutoTranslateEnabled: Bool
    public var presets: [TranslationPreset]
    public var activePresetId: UUID

    public var providerKind: APIProviderKind
    public var baseURL: String
    public var modelName: String
    public var temperature: Double
    public var requestTimeoutSeconds: Double

    public var doubaoNativeHotkey: HotkeyCombo
    public var voiceTranslateHotkey: HotkeyCombo
    public var switchLanguageHotkey: HotkeyCombo
    public var selectionTranslateHotkey: HotkeyCombo
    public var rescueTranslateHotkey: HotkeyCombo

    public var voiceTriggerMode: VoiceTriggerMode
    public var captureDebounceMs: Int
    public var captureTimeoutSeconds: Double
    public var restoreClipboardAfterPaste: Bool
    public var showToastNotifications: Bool
    public var glossaryTerms: String

    // v0.4 reliability & speed options
    public var disableModelThinking: Bool
    public var enableStreamingPreview: Bool
    public var enableCompatibleAppFallback: Bool
    public var adaptiveDebounceEnabled: Bool
    public var enableSoundFeedback: Bool

    public init(
        schemaVersion: Int = AppConfig.currentSchemaVersion,
        isAutoTranslateEnabled: Bool = true,
        presets: [TranslationPreset] = TranslationPreset.defaults,
        activePresetId: UUID = TranslationPreset.cnEnNaturalId,
        providerKind: APIProviderKind = .openAICompatible,
        baseURL: String = "https://api.deepseek.com/v1",
        modelName: String = "deepseek-chat",
        temperature: Double = 0.2,
        requestTimeoutSeconds: Double = AppConfig.defaultRequestTimeoutSeconds,
        doubaoNativeHotkey: HotkeyCombo = .defaultDoubaoNative,
        voiceTranslateHotkey: HotkeyCombo = .defaultVoiceTranslate,
        switchLanguageHotkey: HotkeyCombo = .defaultSwitchLanguage,
        selectionTranslateHotkey: HotkeyCombo = .defaultSelectionTranslate,
        rescueTranslateHotkey: HotkeyCombo = .defaultRescueTranslate,
        voiceTriggerMode: VoiceTriggerMode = .interceptDoubaoNative,
        captureDebounceMs: Int = AppConfig.defaultCaptureDebounceMs,
        captureTimeoutSeconds: Double = AppConfig.defaultCaptureTimeoutSeconds,
        restoreClipboardAfterPaste: Bool = true,
        showToastNotifications: Bool = true,
        glossaryTerms: String = "",
        disableModelThinking: Bool = true,
        enableStreamingPreview: Bool = true,
        enableCompatibleAppFallback: Bool = true,
        adaptiveDebounceEnabled: Bool = true,
        enableSoundFeedback: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.isAutoTranslateEnabled = isAutoTranslateEnabled
        self.presets = presets.isEmpty ? TranslationPreset.defaults : presets
        self.activePresetId = activePresetId
        self.providerKind = providerKind
        self.baseURL = baseURL
        self.modelName = modelName
        self.temperature = temperature
        self.requestTimeoutSeconds = requestTimeoutSeconds
        self.doubaoNativeHotkey = doubaoNativeHotkey
        self.voiceTranslateHotkey = voiceTranslateHotkey
        self.switchLanguageHotkey = switchLanguageHotkey
        self.selectionTranslateHotkey = selectionTranslateHotkey
        self.rescueTranslateHotkey = rescueTranslateHotkey
        self.voiceTriggerMode = voiceTriggerMode
        self.captureDebounceMs = captureDebounceMs
        self.captureTimeoutSeconds = captureTimeoutSeconds
        self.restoreClipboardAfterPaste = restoreClipboardAfterPaste
        self.showToastNotifications = showToastNotifications
        self.glossaryTerms = glossaryTerms
        self.disableModelThinking = disableModelThinking
        self.enableStreamingPreview = enableStreamingPreview
        self.enableCompatibleAppFallback = enableCompatibleAppFallback
        self.adaptiveDebounceEnabled = adaptiveDebounceEnabled
        self.enableSoundFeedback = enableSoundFeedback
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let savedVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.schemaVersion = Self.currentSchemaVersion
        self.isAutoTranslateEnabled = try c.decodeIfPresent(Bool.self, forKey: .isAutoTranslateEnabled) ?? true
        let loadedPresets = try c.decodeIfPresent([TranslationPreset].self, forKey: .presets) ?? TranslationPreset.defaults
        self.presets = loadedPresets.isEmpty ? TranslationPreset.defaults : loadedPresets
        self.activePresetId = try c.decodeIfPresent(UUID.self, forKey: .activePresetId) ?? TranslationPreset.cnEnNaturalId
        self.providerKind = try c.decodeIfPresent(APIProviderKind.self, forKey: .providerKind) ?? .openAICompatible
        self.baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? "https://api.deepseek.com/v1"
        self.modelName = try c.decodeIfPresent(String.self, forKey: .modelName) ?? "deepseek-chat"
        self.temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? 0.2
        self.requestTimeoutSeconds = try c.decodeIfPresent(Double.self, forKey: .requestTimeoutSeconds) ?? Self.defaultRequestTimeoutSeconds
        self.doubaoNativeHotkey = try c.decodeIfPresent(HotkeyCombo.self, forKey: .doubaoNativeHotkey) ?? .defaultDoubaoNative
        self.voiceTranslateHotkey = try c.decodeIfPresent(HotkeyCombo.self, forKey: .voiceTranslateHotkey) ?? .defaultVoiceTranslate
        self.switchLanguageHotkey = try c.decodeIfPresent(HotkeyCombo.self, forKey: .switchLanguageHotkey) ?? .defaultSwitchLanguage
        self.selectionTranslateHotkey = try c.decodeIfPresent(HotkeyCombo.self, forKey: .selectionTranslateHotkey) ?? .defaultSelectionTranslate
        self.rescueTranslateHotkey = try c.decodeIfPresent(HotkeyCombo.self, forKey: .rescueTranslateHotkey) ?? .defaultRescueTranslate

        if savedVersion < 2 {
            // Upgrade v1 configs directly to the reliable native-key intercept mode
            self.voiceTriggerMode = .interceptDoubaoNative
            self.captureDebounceMs = Self.defaultCaptureDebounceMs
            self.captureTimeoutSeconds = Self.defaultCaptureTimeoutSeconds
        } else {
            self.voiceTriggerMode = try c.decodeIfPresent(VoiceTriggerMode.self, forKey: .voiceTriggerMode) ?? .interceptDoubaoNative
            self.captureDebounceMs = try c.decodeIfPresent(Int.self, forKey: .captureDebounceMs) ?? Self.defaultCaptureDebounceMs
            self.captureTimeoutSeconds = try c.decodeIfPresent(Double.self, forKey: .captureTimeoutSeconds) ?? Self.defaultCaptureTimeoutSeconds
        }

        self.restoreClipboardAfterPaste = try c.decodeIfPresent(Bool.self, forKey: .restoreClipboardAfterPaste) ?? true
        self.showToastNotifications = try c.decodeIfPresent(Bool.self, forKey: .showToastNotifications) ?? true
        self.glossaryTerms = try c.decodeIfPresent(String.self, forKey: .glossaryTerms) ?? ""
        self.disableModelThinking = try c.decodeIfPresent(Bool.self, forKey: .disableModelThinking) ?? true
        self.enableStreamingPreview = try c.decodeIfPresent(Bool.self, forKey: .enableStreamingPreview) ?? true
        self.enableCompatibleAppFallback = try c.decodeIfPresent(Bool.self, forKey: .enableCompatibleAppFallback) ?? true
        self.adaptiveDebounceEnabled = try c.decodeIfPresent(Bool.self, forKey: .adaptiveDebounceEnabled) ?? true
        self.enableSoundFeedback = try c.decodeIfPresent(Bool.self, forKey: .enableSoundFeedback) ?? true
    }

    public var activePreset: TranslationPreset {
        presets.first { $0.id == activePresetId } ?? presets.first ?? TranslationPreset.defaults[0]
    }

    public mutating func cycleNextPreset() -> TranslationPreset {
        guard !presets.isEmpty else { return TranslationPreset.defaults[0] }
        let currentIndex = presets.firstIndex { $0.id == activePresetId } ?? 0
        let nextIndex = (currentIndex + 1) % presets.count
        activePresetId = presets[nextIndex].id
        return presets[nextIndex]
    }
}

public final class AppConfigStore {
    private static let configStorageKey = "com.voicebridge.app.config.v1"
    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func load() -> AppConfig {
        guard let data = userDefaults.data(forKey: Self.configStorageKey),
              let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return AppConfig()
        }
        return decoded
    }

    public func save(_ config: AppConfig) {
        guard let data = try? JSONEncoder().encode(config) else { return }
        userDefaults.set(data, forKey: Self.configStorageKey)
    }
}
