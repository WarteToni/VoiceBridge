import XCTest
@testable import VoiceBridgeCore

final class HotkeyComboTests: XCTestCase {
    func testSideSpecificModifierChordDistinguishesLeftAndRight() {
        let translateChord = HotkeyCombo.defaultVoiceTranslate
        let doubaoChord = HotkeyCombo.defaultDoubaoNative

        XCTAssertTrue(translateChord.matches(pressedModifierKeys: [.rightCommand, .rightShift], keyCode: nil))
        XCTAssertFalse(translateChord.matches(pressedModifierKeys: [.leftCommand, .rightShift], keyCode: nil))
        XCTAssertFalse(translateChord.matches(pressedModifierKeys: [.rightCommand, .rightOption], keyCode: nil))

        XCTAssertTrue(doubaoChord.matches(pressedModifierKeys: [.rightCommand, .rightOption], keyCode: nil))
        XCTAssertFalse(doubaoChord.matches(pressedModifierKeys: [.rightCommand, .rightShift], keyCode: nil))
    }

    func testNonSideSpecificKeyComboMatchesEitherSideModifier() {
        let selectionCombo = HotkeyCombo.defaultSelectionTranslate

        XCTAssertTrue(selectionCombo.matches(pressedModifierKeys: [.leftOption], keyCode: 17))
        XCTAssertTrue(selectionCombo.matches(pressedModifierKeys: [.rightOption], keyCode: 17))
        XCTAssertFalse(selectionCombo.matches(pressedModifierKeys: [.leftOption, .leftCommand], keyCode: 17))
        XCTAssertFalse(selectionCombo.matches(pressedModifierKeys: [.leftOption], keyCode: 37))
    }

    func testDisplayStringFormatting() {
        XCTAssertEqual(HotkeyCombo.defaultDoubaoNative.displayString, "右⌥ + 右⌘")
        XCTAssertEqual(HotkeyCombo.defaultVoiceTranslate.displayString, "右⇧ + 右⌘")
        XCTAssertEqual(HotkeyCombo.defaultSwitchLanguage.displayString, "⌃ + ⌥ + L")
        XCTAssertEqual(HotkeyCombo.defaultSelectionTranslate.displayString, "⌥ + T")
    }
}
