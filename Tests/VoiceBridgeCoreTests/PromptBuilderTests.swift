import XCTest
@testable import VoiceBridgeCore

final class PromptBuilderTests: XCTestCase {
    func testBidirectionalGermanFormalPresetIncludesSieRule() {
        let preset = TranslationPreset.defaults.first { $0.id == TranslationPreset.cnDeFormalId }!
        let payload = PromptBuilder.build(text: "  明天下午三点方便开会吗？  ", preset: preset)

        XCTAssertTrue(payload.systemPrompt.contains("bidirectional translator"))
        XCTAssertTrue(payload.systemPrompt.contains("Simplified Chinese"))
        XCTAssertTrue(payload.systemPrompt.contains("German"))
        XCTAssertTrue(payload.systemPrompt.contains("Sie"))
        XCTAssertTrue(payload.systemPrompt.contains("Output ONLY the final translated text"))
        XCTAssertEqual(payload.userPrompt, "明天下午三点方便开会吗？")
    }

    func testUnidirectionalPresetTargetsTargetLanguageOnly() {
        let preset = TranslationPreset(
            name: "任意 → 日语",
            shortLabel: "JP",
            sourceLanguage: "Auto",
            targetLanguage: "Japanese",
            isBidirectional: false,
            toneInstruction: "Polite desu/masu form."
        )
        let payload = PromptBuilder.build(text: "谢谢你的帮助", preset: preset)

        XCTAssertFalse(payload.systemPrompt.contains("bidirectional"))
        XCTAssertTrue(payload.systemPrompt.contains("into Japanese"))
        XCTAssertTrue(payload.systemPrompt.contains("desu/masu"))
    }

    func testGlossaryTermsAppendedWhenProvided() {
        let payload = PromptBuilder.build(
            text: "发给产品研发团队",
            preset: TranslationPreset.defaults[0],
            glossaryTerms: "大模型 -> LLM"
        )
        XCTAssertTrue(payload.systemPrompt.contains("Preferred terminology / glossary"))
        XCTAssertTrue(payload.systemPrompt.contains("大模型 -> LLM"))
    }
}
