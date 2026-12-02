import CoreGraphics
import Foundation
import VoiceBridgeCore

public final class DoubaoTrigger {
    private static let interKeyDelayMicroseconds: useconds_t = 15_000
    private var activeCombo: HotkeyCombo?

    public init() {}

    public func pressStart(combo: HotkeyCombo) {
        guard combo.isModifierOnly, !combo.modifierKeys.isEmpty else { return }
        activeCombo = combo

        let ordered = combo.modifierKeys.sorted { $0.displayOrder < $1.displayOrder }
        var rawFlags: UInt64 = 0

        for (index, mod) in ordered.enumerated() {
            rawFlags |= cgFlag(for: mod.family).rawValue
            rawFlags |= HotkeyEventConstants.deviceBitmask(for: mod)
            postModifierEvent(keyCode: mod.keyCode, flags: CGEventFlags(rawValue: rawFlags))
            if index < ordered.count - 1 {
                usleep(Self.interKeyDelayMicroseconds)
            }
        }
    }

    public func pressStop() {
        guard let combo = activeCombo else { return }
        activeCombo = nil

        let ordered = combo.modifierKeys.sorted { $0.displayOrder < $1.displayOrder }
        var rawFlags: UInt64 = ordered.reduce(0) { acc, mod in
            acc | cgFlag(for: mod.family).rawValue | HotkeyEventConstants.deviceBitmask(for: mod)
        }

        for (index, mod) in ordered.reversed().enumerated() {
            rawFlags &= ~cgFlag(for: mod.family).rawValue
            rawFlags &= ~HotkeyEventConstants.deviceBitmask(for: mod)
            postModifierEvent(keyCode: mod.keyCode, flags: CGEventFlags(rawValue: rawFlags))
            if index < ordered.count - 1 {
                usleep(Self.interKeyDelayMicroseconds)
            }
        }
    }

    private func postModifierEvent(keyCode: UInt16, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false) else {
            return
        }
        event.type = .flagsChanged
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: HotkeyEventConstants.syntheticEventTag)
        event.post(tap: .cghidEventTap)
    }

    private func cgFlag(for family: ModifierFamily) -> CGEventFlags {
        switch family {
        case .command: return .maskCommand
        case .option: return .maskAlternate
        case .shift: return .maskShift
        case .control: return .maskControl
        case .function: return .maskSecondaryFn
        }
    }
}
