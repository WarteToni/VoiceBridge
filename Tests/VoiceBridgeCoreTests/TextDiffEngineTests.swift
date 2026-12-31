import XCTest
@testable import VoiceBridgeCore

final class TextDiffEngineTests: XCTestCase {
    func testAppendChineseParagraphToEmptyDocument() {
        let delta = TextDiffEngine.computeInsertion(
            before: "",
            after: "明天下午三点开会，请提前准备方案。"
        )
        XCTAssertEqual(delta?.utf16Location, 0)
        XCTAssertEqual(delta?.utf16Length, "明天下午三点开会，请提前准备方案。".utf16.count)
        XCTAssertEqual(delta?.insertedText, "明天下午三点开会，请提前准备方案。")
    }

    func testInsertInMiddleOfExistingEmail() {
        let before = "Hi Alex,\n\n\nBest regards,\nYang"
        let inserted = "我想确认一下下周的发货安排，请尽快回复。"
        let after = "Hi Alex,\n\n\(inserted)\nBest regards,\nYang"
        let cursorOffset = "Hi Alex,\n\n".utf16.count

        let delta = TextDiffEngine.computeInsertion(
            before: before,
            after: after,
            preferredInsertionUTF16Offset: cursorOffset
        )

        XCTAssertEqual(delta?.utf16Location, cursorOffset)
        XCTAssertEqual(delta?.utf16Length, inserted.utf16.count)
        XCTAssertEqual(delta?.insertedText, inserted)
    }

    func testUTF16OffsetsRemainAccurateWithEmojiBeforeInsertion() {
        let before = "👋 你好，"
        let inserted = "这是整理后的内容"
        let after = before + inserted

        let delta = TextDiffEngine.computeInsertion(
            before: before,
            after: after,
            preferredInsertionUTF16Offset: before.utf16.count
        )

        // 👋 is 2 UTF-16 code units
        XCTAssertEqual(delta?.utf16Location, before.utf16.count)
        XCTAssertEqual(delta?.utf16Length, inserted.utf16.count)
        XCTAssertEqual(delta?.insertedText, inserted)
    }

    func testRepeatedCharacterBoundaryUsesPreferredCursorOffset() {
        let before = "aa"
        let after = "a测试a"
        let delta = TextDiffEngine.computeInsertion(
            before: before,
            after: after,
            preferredInsertionUTF16Offset: 1
        )
        XCTAssertEqual(delta?.utf16Location, 1)
        XCTAssertEqual(delta?.insertedText, "测试")
    }

    func testNoInsertionOrWhitespaceOnlyReturnsNil() {
        XCTAssertNil(TextDiffEngine.computeInsertion(before: "hello", after: "hello"))
        XCTAssertNil(TextDiffEngine.computeInsertion(before: "hello", after: "hell"))
        XCTAssertNil(TextDiffEngine.computeInsertion(before: "hello", after: "hello   "))
    }

    func testReplacingLongSelectionWithShorterSpeechText() {
        let before = "Hello, this is a very long placeholder paragraph to replace."
        let selected = "this is a very long placeholder paragraph"
        let offset = "Hello, ".utf16.count
        let after = "Hello, 简短新内容 to replace."

        let delta = TextDiffEngine.computeInsertion(
            before: before,
            after: after,
            preferredInsertionUTF16Offset: offset,
            selectedUTF16Length: selected.utf16.count
        )

        XCTAssertEqual(delta?.utf16Location, offset)
        XCTAssertEqual(delta?.utf16Length, "简短新内容".utf16.count)
        XCTAssertEqual(delta?.insertedText, "简短新内容")
    }

    func testAdaptiveDebounceWaitsForDoubaoPolishThenAccelerates() {
        let pasteFirst = TextDiffEngine.computeAdaptiveDebounceSeconds(
            channel: .pasteboardCommit,
            textLength: 40,
            revisionCount: 1,
            baseDebounceMs: 680,
            adaptiveEnabled: true
        )
        XCTAssertEqual(pasteFirst, 0.34, accuracy: 0.001)

        // First raw AX draft waits patiently for Doubao's smart organization pass
        let rawDraftLong = TextDiffEngine.computeAdaptiveDebounceSeconds(
            channel: .accessibilityDiff,
            textLength: 40,
            revisionCount: 1,
            baseDebounceMs: 680,
            adaptiveEnabled: true
        )
        XCTAssertEqual(rawDraftLong, 0.68, accuracy: 0.001)

        // Once Doubao rewrites the draft into polished text (revision >= 2), trigger fast
        let polishedRevision = TextDiffEngine.computeAdaptiveDebounceSeconds(
            channel: .accessibilityDiff,
            textLength: 40,
            revisionCount: 2,
            baseDebounceMs: 680,
            adaptiveEnabled: true
        )
        XCTAssertEqual(polishedRevision, 0.24, accuracy: 0.001)

        let disabledDelay = TextDiffEngine.computeAdaptiveDebounceSeconds(
            channel: .pasteboardCommit,
            textLength: 8,
            revisionCount: 2,
            baseDebounceMs: 680,
            adaptiveEnabled: false
        )
        XCTAssertEqual(disabledDelay, 0.68, accuracy: 0.001)
    }
}
