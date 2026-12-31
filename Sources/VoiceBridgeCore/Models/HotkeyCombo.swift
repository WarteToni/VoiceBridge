import Foundation

public enum ModifierKey: String, Codable, CaseIterable, Hashable, Sendable {
    case leftCommand
    case rightCommand
    case leftOption
    case rightOption
    case leftShift
    case rightShift
    case leftControl
    case rightControl
    case function

    public var keyCode: UInt16 {
        switch self {
        case .leftCommand: return 55
        case .rightCommand: return 54
        case .leftShift: return 56
        case .rightShift: return 60
        case .leftOption: return 58
        case .rightOption: return 61
        case .leftControl: return 59
        case .rightControl: return 62
        case .function: return 63
        }
    }

    public var displayOrder: Int {
        switch self {
        case .function: return 0
        case .leftControl: return 1
        case .rightControl: return 2
        case .leftOption: return 3
        case .rightOption: return 4
        case .leftShift: return 5
        case .rightShift: return 6
        case .leftCommand: return 7
        case .rightCommand: return 8
        }
    }

    public var family: ModifierFamily {
        switch self {
        case .leftCommand, .rightCommand: return .command
        case .leftOption, .rightOption: return .option
        case .leftShift, .rightShift: return .shift
        case .leftControl, .rightControl: return .control
        case .function: return .function
        }
    }

    public func symbol(sideSpecific: Bool) -> String {
        if !sideSpecific {
            return family.symbol
        }
        switch self {
        case .leftCommand: return "左⌘"
        case .rightCommand: return "右⌘"
        case .leftOption: return "左⌥"
        case .rightOption: return "右⌥"
        case .leftShift: return "左⇧"
        case .rightShift: return "右⇧"
        case .leftControl: return "左⌃"
        case .rightControl: return "右⌃"
        case .function: return "Fn"
        }
    }

    public static func from(keyCode: UInt16) -> ModifierKey? {
        allCases.first { $0.keyCode == keyCode }
    }
}

public enum ModifierFamily: String, Hashable, Sendable {
    case command
    case option
    case shift
    case control
    case function

    public var symbol: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .control: return "⌃"
        case .function: return "Fn"
        }
    }
}

public struct HotkeyCombo: Codable, Equatable, Hashable, Sendable {
    public var modifierKeys: Set<ModifierKey>
    public var keyCode: UInt16?
    public var sideSpecificModifiers: Bool

    public init(
        modifierKeys: Set<ModifierKey>,
        keyCode: UInt16? = nil,
        sideSpecificModifiers: Bool? = nil
    ) {
        self.modifierKeys = modifierKeys
        self.keyCode = keyCode
        self.sideSpecificModifiers = sideSpecificModifiers ?? (keyCode == nil)
    }

    public var isModifierOnly: Bool {
        keyCode == nil
    }

    public var displayString: String {
        let sortedMods = modifierKeys.sorted { $0.displayOrder < $1.displayOrder }
        var parts: [String] = []
        if sideSpecificModifiers {
            parts = sortedMods.map { $0.symbol(sideSpecific: true) }
        } else {
            var seen = Set<ModifierFamily>()
            for mod in sortedMods where !seen.contains(mod.family) {
                seen.insert(mod.family)
                parts.append(mod.family.symbol)
            }
        }
        if let code = keyCode {
            parts.append(Self.keyName(for: code))
        }
        return parts.joined(separator: " + ")
    }

    public func matches(pressedModifierKeys: Set<ModifierKey>, keyCode: UInt16?) -> Bool {
        guard self.keyCode == keyCode else { return false }
        guard !modifierKeys.isEmpty || keyCode != nil else { return false }

        if sideSpecificModifiers {
            return pressedModifierKeys == modifierKeys
        } else {
            let expectedFamilies = Set(modifierKeys.map(\.family))
            let actualFamilies = Set(pressedModifierKeys.map(\.family))
            return expectedFamilies == actualFamilies
        }
    }

    public static let defaultDoubaoNative = HotkeyCombo(
        modifierKeys: [.rightCommand, .rightOption],
        keyCode: nil,
        sideSpecificModifiers: true
    )

    public static let defaultVoiceTranslate = HotkeyCombo(
        modifierKeys: [.rightCommand, .rightShift],
        keyCode: nil,
        sideSpecificModifiers: true
    )

    public static let defaultSwitchLanguage = HotkeyCombo(
        modifierKeys: [.leftControl, .leftOption],
        keyCode: 37, // L
        sideSpecificModifiers: false
    )

    public static let defaultSelectionTranslate = HotkeyCombo(
        modifierKeys: [.leftOption],
        keyCode: 17, // T
        sideSpecificModifiers: false
    )

    public static let defaultRescueTranslate = HotkeyCombo(
        modifierKeys: [.leftOption],
        keyCode: 15, // R
        sideSpecificModifiers: false
    )

    public static func keyName(for keyCode: UInt16) -> String {
        let table: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "Return",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space",
            50: "`", 51: "Delete", 53: "Esc",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
            103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1"
        ]
        return table[keyCode] ?? "Key(\(keyCode))"
    }
}
