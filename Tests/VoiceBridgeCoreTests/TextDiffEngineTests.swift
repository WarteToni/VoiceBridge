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
}
