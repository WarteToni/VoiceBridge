import ApplicationServices
import CoreGraphics
import Foundation
import VoiceBridgeCore

public enum HotkeyEventConstants {
    /// Magic userData tag placed on all synthetic CGEvents emitted by VoiceBridge
    /// so HotkeyMonitor ignores its own generated keystrokes.
    public static let syntheticEventTag: Int64 = 0x5642_5247 // "VBRG"

    // Exact macOS IOKit/hidsystem/IOLLEvent.h device-dependent left/right modifier bitmasks
    public static let leftControlMask: UInt64 = 0x0000_0001
    public static let leftShiftMask: UInt64 = 0x0000_0002
    public static let rightShiftMask: UInt64 = 0x0000_0004
    public static let leftCommandMask: UInt64 = 0x0000_0008
    public static let rightCommandMask: UInt64 = 0x0000_0010
    public static let leftOptionMask: UInt64 = 0x0000_0020
    public static let rightOptionMask: UInt64 = 0x0000_0040
    public static let rightControlMask: UInt64 = 0x0000_2000

    public static func deviceBitmask(for key: ModifierKey) -> UInt64 {
        switch key {
        case .leftControl: return leftControlMask
        case .leftShift: return leftShiftMask
        case .rightShift: return rightShiftMask
        case .leftCommand: return leftCommandMask
        case .rightCommand: return rightCommandMask
        case .leftOption: return leftOptionMask
        case .rightOption: return rightOptionMask
        case .rightControl: return rightControlMask
        case .function: return CGEventFlags.maskSecondaryFn.rawValue
        }
    }

    public static func decodePressedModifiers(from flags: CGEventFlags) -> Set<ModifierKey> {
        let raw = flags.rawValue
        var set: Set<ModifierKey> = []

        if (raw & leftCommandMask) != 0 { set.insert(.leftCommand) }
        if (raw & rightCommandMask) != 0 { set.insert(.rightCommand) }
        if (raw & leftOptionMask) != 0 { set.insert(.leftOption) }
        if (raw & rightOptionMask) != 0 { set.insert(.rightOption) }
        if (raw & leftShiftMask) != 0 { set.insert(.leftShift) }
        if (raw & rightShiftMask) != 0 { set.insert(.rightShift) }
        if (raw & leftControlMask) != 0 { set.insert(.leftControl) }
        if (raw & rightControlMask) != 0 { set.insert(.rightControl) }
        if flags.contains(.maskSecondaryFn) { set.insert(.function) }

        // Fallback when virtual keyboards set only generic flags without side bits
        if flags.contains(.maskCommand) && !set.contains(.leftCommand) && !set.contains(.rightCommand) {
            set.insert(.leftCommand)
        }
        if flags.contains(.maskAlternate) && !set.contains(.leftOption) && !set.contains(.rightOption) {
            set.insert(.leftOption)
        }
        if flags.contains(.maskShift) && !set.contains(.leftShift) && !set.contains(.rightShift) {
            set.insert(.leftShift)
        }
        if flags.contains(.maskControl) && !set.contains(.leftControl) && !set.contains(.rightControl) {
            set.insert(.leftControl)
        }
        return set
    }
}

public enum HotkeyAction {
    case doubaoNativeDown
    case doubaoNativeUp
    case armOneShotTranslation
    case voiceTranslateDown
    case voiceTranslateUp
    case switchLanguage
    case selectionTranslate
    case rescueTranslate
    case escapePressed
    case returnPressed
}

public final class HotkeyMonitor {
    public var onAction: ((HotkeyAction) -> Void)?
    public var onDiagnosticKeyEvent: ((String) -> Void)?
    public var isHUDActiveProvider: (() -> Bool)?
    public var shouldConsumeReturnKeyProvider: (() -> Bool)?

    private var config: AppConfig
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private var pressedModifiers: Set<ModifierKey> = []
    public private(set) var isDoubaoNativeHeld = false
    private var isVoiceChordHeld = false

    private var recordingHandler: ((HotkeyCombo) -> Void)?
    private var recordingModifierOnly = false
    private var peakRecordedModifiers: Set<ModifierKey> = []

    public init(config: AppConfig) {
        self.config = config
    }

    deinit {
        stop()
    }

    public func updateConfig(_ newConfig: AppConfig) {
        config = newConfig
    }

    public var isRunning: Bool {
        eventTap != nil
    }

    @discardableResult
    public func start() -> Bool {
        if eventTap != nil { return true }

        let mask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handleEvent(type: type, event: event)
            },
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    public func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        pressedModifiers.removeAll()
        isDoubaoNativeHeld = false
        isVoiceChordHeld = false
    }

    public func beginRecording(modifierOnly: Bool, completion: @escaping (HotkeyCombo) -> Void) {
        recordingModifierOnly = modifierOnly
        peakRecordedModifiers.removeAll()
        recordingHandler = completion
    }

    public func cancelRecording() {
        recordingHandler = nil
        peakRecordedModifiers.removeAll()
    }

    // MARK: - Event Handling

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if event.getIntegerValueField(.eventSourceUserData) == HotkeyEventConstants.syntheticEventTag {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))

        switch type {
        case .flagsChanged:
            pressedModifiers = HotkeyEventConstants.decodePressedModifiers(from: event.flags)
            if !pressedModifiers.isEmpty {
                let preview = HotkeyCombo(modifierKeys: pressedModifiers, keyCode: nil, sideSpecificModifiers: true).displayString
                DispatchQueue.main.async { [weak self] in
                    self?.onDiagnosticKeyEvent?(preview)
                }
            }
            if recordingHandler != nil {
                handleRecordingFlagsChanged()
                return Unmanaged.passUnretained(event)
            }
            handleModifierChordChecks()
            return Unmanaged.passUnretained(event)

        case .keyDown:
            pressedModifiers = HotkeyEventConstants.decodePressedModifiers(from: event.flags)
            if recordingHandler != nil {
                if keyCode == 53 {
                    cancelRecording()
                    return nil
                }
                if !recordingModifierOnly && !pressedModifiers.isEmpty {
                    let combo = HotkeyCombo(
                        modifierKeys: pressedModifiers,
                        keyCode: keyCode,
                        sideSpecificModifiers: false
                    )
                    finishRecording(with: combo)
                    return nil
                }
                return nil
            }

            // F19 (keyCode 80): hardware-bridge one-shot trigger from Karabiner-Elements
            if keyCode == 80 {
                let isAutoRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                if !isAutoRepeat {
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(.armOneShotTranslation)
                    }
                }
                return nil
            }

            if keyCode == 53, isHUDActiveProvider?() == true {
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.escapePressed)
                }
                return nil
            }

            // Return (36) / Keypad Enter (76) while actionable HUD (waiting/error/rescue) is shown
            if (keyCode == 36 || keyCode == 76),
               pressedModifiers.isEmpty,
               shouldConsumeReturnKeyProvider?() == true {
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.returnPressed)
                }
                return nil
            }

            let isAutoRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !isAutoRepeat {
                if config.switchLanguageHotkey.matches(pressedModifierKeys: pressedModifiers, keyCode: keyCode) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(.switchLanguage)
                    }
                    return nil
                }

                if config.selectionTranslateHotkey.matches(pressedModifierKeys: pressedModifiers, keyCode: keyCode) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(.selectionTranslate)
                    }
                    return nil
                }

                if config.rescueTranslateHotkey.matches(pressedModifierKeys: pressedModifiers, keyCode: keyCode) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(.rescueTranslate)
                    }
                    return nil
                }

                if !config.voiceTranslateHotkey.isModifierOnly,
                   config.voiceTranslateHotkey.matches(pressedModifierKeys: pressedModifiers, keyCode: keyCode) {
                    isVoiceChordHeld = true
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(.voiceTranslateDown)
                    }
                    return nil
                }
            }
            return Unmanaged.passUnretained(event)

        case .keyUp:
            if isVoiceChordHeld,
               let targetCode = config.voiceTranslateHotkey.keyCode,
               targetCode == keyCode {
                isVoiceChordHeld = false
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.voiceTranslateUp)
                }
                return nil
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleModifierChordChecks() {
        // 1. Always observe Doubao native push-to-talk chord passively (never swallowed!)
        // Use superset match when already holding so a transient extra modifier (e.g., Karabiner handoff)
        // does not prematurely split a single voice session.
        if config.doubaoNativeHotkey.isModifierOnly {
            let exactNative = config.doubaoNativeHotkey.matches(
                pressedModifierKeys: pressedModifiers,
                keyCode: nil
            )
            let holdingNative = isDoubaoNativeHeld
                && config.doubaoNativeHotkey.modifierKeys.isSubset(of: pressedModifiers)
            let matchedNative = exactNative || holdingNative

            if matchedNative && !isDoubaoNativeHeld {
                isDoubaoNativeHeld = true
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.doubaoNativeDown)
                }
            } else if !matchedNative && isDoubaoNativeHeld {
                isDoubaoNativeHeld = false
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.doubaoNativeUp)
                }
            }
        }

        // 2. Observe optional dedicated voice-translate chord
        if config.voiceTranslateHotkey.isModifierOnly {
            let matchedVoice = config.voiceTranslateHotkey.matches(
                pressedModifierKeys: pressedModifiers,
                keyCode: nil
            )
            if matchedVoice && !isVoiceChordHeld {
                isVoiceChordHeld = true
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.voiceTranslateDown)
                }
            } else if !matchedVoice && isVoiceChordHeld {
                isVoiceChordHeld = false
                DispatchQueue.main.async { [weak self] in
                    self?.onAction?(.voiceTranslateUp)
                }
            }
        }
    }

    private func handleRecordingFlagsChanged() {
        if !pressedModifiers.isEmpty {
            if pressedModifiers.count >= peakRecordedModifiers.count {
                peakRecordedModifiers = pressedModifiers
            }
        } else if recordingModifierOnly && !peakRecordedModifiers.isEmpty {
            let combo = HotkeyCombo(
                modifierKeys: peakRecordedModifiers,
                keyCode: nil,
                sideSpecificModifiers: true
            )
            finishRecording(with: combo)
        }
    }

    private func finishRecording(with combo: HotkeyCombo) {
        let handler = recordingHandler
        recordingHandler = nil
        peakRecordedModifiers.removeAll()
        DispatchQueue.main.async {
            handler?(combo)
        }
    }
}
