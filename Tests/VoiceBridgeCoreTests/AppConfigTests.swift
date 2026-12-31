import XCTest
@testable import VoiceBridgeCore

final class AppConfigTests: XCTestCase {
    func testDefaultPresetsIncludeEnglishAndGermanModes() {
        let config = AppConfig()
        XCTAssertEqual(config.presets.count, 4)
        XCTAssertEqual(config.activePreset.shortLabel, "EN")
    }

    func testCycleNextPresetWrapsAround() {
        var config = AppConfig()
        XCTAssertEqual(config.cycleNextPreset().shortLabel, "EN·Mail")
        XCTAssertEqual(config.cycleNextPreset().shortLabel, "DE")
        XCTAssertEqual(config.cycleNextPreset().shortLabel, "DE·Sie")
        XCTAssertEqual(config.cycleNextPreset().shortLabel, "EN")
    }

    func testConfigStoreRoundTrip() {
        let suiteName = "com.voicebridge.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppConfigStore(userDefaults: defaults)
        var config = AppConfig()
        config.providerKind = .geminiNative
        config.baseURL = "https://generativelanguage.googleapis.com"
        config.modelName = "gemini-2.5-flash"
        config.voiceTriggerMode = .manualInHUD
        config.activePresetId = TranslationPreset.cnDeFormalId

        store.save(config)
        let loaded = store.load()
        XCTAssertEqual(loaded, config)
    }

    func testHistoryStoreCapsAtMaxItems() {
        var store = HistoryStore(maxItems: 2)
        store.record(HistoryItem(presetName: "A", presetShortLabel: "EN", sourceText: "1", translatedText: "one"))
        store.record(HistoryItem(presetName: "B", presetShortLabel: "DE", sourceText: "2", translatedText: "zwei"))
        store.record(HistoryItem(presetName: "C", presetShortLabel: "EN", sourceText: "3", translatedText: "three"))

        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(store.items[0].sourceText, "3")
        XCTAssertEqual(store.items[1].sourceText, "2")
    }

    func testLegacyV03ConfigUpgradesCleanlyWithV04Defaults() throws {
        let legacyJSON = """
        {
          "schemaVersion": 2,
          "isAutoTranslateEnabled": true,
          "providerKind": "openAICompatible",
          "baseURL": "https://open.bigmodel.cn/api/coding/paas/v4",
          "modelName": "glm-5.3-flash",
          "voiceTriggerMode": "interceptDoubaoNative",
          "captureDebounceMs": 680
        }
        """
        let decoded = try JSONDecoder().decode(AppConfig.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.modelName, "glm-5.3-flash")
        XCTAssertTrue(decoded.disableModelThinking)
        XCTAssertTrue(decoded.enableStreamingPreview)
        XCTAssertTrue(decoded.enableCompatibleAppFallback)
        XCTAssertTrue(decoded.adaptiveDebounceEnabled)
        XCTAssertEqual(decoded.rescueTranslateHotkey, .defaultRescueTranslate)
    }

    func testKeychainAccountKeySeparatesProvidersByHost() {
        let bigModel = KeychainStore.accountKey(for: .openAICompatible, baseURL: "https://open.bigmodel.cn/api/paas/v4")
        let deepSeek = KeychainStore.accountKey(for: .openAICompatible, baseURL: "https://api.deepseek.com/v1")
        XCTAssertNotEqual(bigModel, deepSeek)
        XCTAssertEqual(bigModel, "api-key-openAICompatible-open.bigmodel.cn")
        XCTAssertEqual(deepSeek, "api-key-openAICompatible-api.deepseek.com")
    }
}
