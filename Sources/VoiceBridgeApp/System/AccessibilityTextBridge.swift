import AppKit
import ApplicationServices
import Foundation
import VoiceBridgeCore

public struct FocusedTextSnapshot {
    public let appPID: pid_t
    public let appName: String
    public let bundleIdentifier: String?
    public let element: AXUIElement
    public let text: String
    public let selectedRange: CFRange?
}

@MainActor
public final class AccessibilityTextBridge {
    private var enabledManualAXPIDs: Set<pid_t> = []

    /// Known apps whose custom/Qt/self-drawn chat inputs often fail to expose live AXValue.
    private static let knownCompatibleOnlyBundleIDs: Set<String> = [
        "com.tencent.xinWeChat",
        "com.tencent.qq",
        "ru.keepcoder.Telegram"
    ]

    public init() {}

    /// Proactively enables AX trees as soon as the user switches to an application so that
    /// Chromium/Electron/Qt apps are already warmed up before the voice hotkey is pressed.
    public func prewarmApplication(pid: pid_t) {
        enableManualAccessibilityIfNeeded(pid: pid)
    }

    public func isKnownCompatibleOnlyApp(bundleIdentifier: String?) -> Bool {
        guard let bid = bundleIdentifier else { return false }
        return Self.knownCompatibleOnlyBundleIDs.contains(bid)
    }

    /// Captures the currently focused editable text element's full string and caret offset
    /// right before Doubao starts voice recording. Never steals focus.
    public func captureFocusedSnapshot() -> FocusedTextSnapshot? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return nil
        }

        let pid = frontApp.processIdentifier
        enableManualAccessibilityIfNeeded(pid: pid)

        guard let element = focusedTextElement(for: pid),
              let text = readTextValue(from: element) else {
            return nil
        }

        let range = readSelectedRange(from: element)
        return FocusedTextSnapshot(
            appPID: pid,
            appName: frontApp.localizedName ?? "当前应用",
            bundleIdentifier: frontApp.bundleIdentifier,
            element: element,
            text: text,
            selectedRange: range
        )
    }

    /// Reads the latest text value from the captured element (or falls back to current focused element in same app).
    public func readLatestText(matching snapshot: FocusedTextSnapshot) -> (element: AXUIElement, text: String)? {
        if let text = readTextValue(from: snapshot.element) {
            return (snapshot.element, text)
        }
        if let current = focusedTextElement(for: snapshot.appPID),
           let text = readTextValue(from: current) {
            return (current, text)
        }
        return nil
    }

    /// Attempts to read text dynamically for an app even if initial snapshot failed (e.g. cold Electron AX tree).
    public func readCurrentText(for pid: pid_t) -> (element: AXUIElement, text: String)? {
        enableManualAccessibilityIfNeeded(pid: pid)
        guard let current = focusedTextElement(for: pid),
              let text = readTextValue(from: current) else {
            return nil
        }
        return (current, text)
    }

    /// Determines whether the currently focused UI control accepts text input (vs read-only web page / PDF / chat log).
    public func isFocusedElementEditable() -> Bool? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return nil
        }
        let pid = frontApp.processIdentifier
        enableManualAccessibilityIfNeeded(pid: pid)

        guard let element = focusedUIElement(for: pid) else {
            return nil
        }

        // Check role first
        if let role = readStringAttribute(kAXRoleAttribute as CFString, from: element) {
            if role == kAXTextFieldRole as String || role == kAXTextAreaRole as String || role == kAXComboBoxRole as String {
                var settable: DarwinBoolean = false
                if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success {
                    return settable.boolValue
                }
                return true
            }
            // Web contenteditable areas often report AXWebArea or AXGroup with settable AXValue/AXSelectedText
            var selectedTextSettable: DarwinBoolean = false
            if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &selectedTextSettable) == .success,
               selectedTextSettable.boolValue {
                return true
            }
            var valueSettable: DarwinBoolean = false
            if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &valueSettable) == .success,
               valueSettable.boolValue {
                return true
            }
            if role == "AXWebArea" || role == kAXStaticTextRole as String || role == "AXScrollArea" {
                return false
            }
        }
        return nil
    }

    /// Selects the exact UTF-16 character range inside the target AXUIElement and verifies it took effect.
    public func selectUTF16Range(location: Int, length: Int, in element: AXUIElement) -> Bool {
        var target = CFRange(location: location, length: length)
        guard let axValue = AXValueCreate(.cfRange, &target) else {
            return false
        }
        let status = AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            axValue
        )
        guard status == .success else { return false }

        if let verified = readSelectedRange(from: element) {
            return verified.location == location && verified.length == length
        }
        return true
    }

    /// Attempts direct AXSelectedText replacement (instant, zero clipboard flicker in Cocoa/WebKit/Mail).
    /// Verifies that the underlying text actually changed before reporting success so Electron/Qt
    /// apps that silently ignore AXSelectedText cleanly fall back to Cmd+V.
    public func replaceSelectionDirectly(
        in element: AXUIElement,
        with replacement: String,
        previousText: String? = nil
    ) -> Bool {
        let before = previousText ?? readTextValue(from: element)
        let status = AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            replacement as CFTypeRef
        )
        guard status == .success else { return false }

        guard let after = readTextValue(from: element) else {
            return false
        }
        if let before, after == before, !replacement.isEmpty {
            return false
        }
        return after.contains(replacement)
    }

    // MARK: - Helpers

    private func enableManualAccessibilityIfNeeded(pid: pid_t) {
        guard !enabledManualAXPIDs.contains(pid) else { return }
        enabledManualAXPIDs.insert(pid)
        let appElement = AXUIElementCreateApplication(pid)
        // Enables full Accessibility text tree in Chromium, Chrome, Arc, Doubao Browser, Electron, VS Code, Slack, Feishu
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // Also enables Qt / cross-platform UI accessibility (WeChat 4.x, Telegram, etc.)
        AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }

    private func focusedTextElement(for pid: pid_t) -> AXUIElement? {
        guard let focused = focusedUIElement(for: pid) else { return nil }
        if readTextValue(from: focused) != nil {
            return focused
        }
        // Some Qt/Electron wrappers focus a container whose immediate child is the actual AXTextArea
        if let childText = findTextChild(in: focused, depth: 2) {
            return childText
        }
        return focused
    }

    private func findTextChild(in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth > 0 else { return nil }
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return nil
        }

        for child in children.prefix(12) {
            if let role = readStringAttribute(kAXRoleAttribute as CFString, from: child),
               (role == kAXTextAreaRole as String || role == kAXTextFieldRole as String),
               readTextValue(from: child) != nil {
                return child
            }
            if let nested = findTextChild(in: child, depth: depth - 1) {
                return nested
            }
        }
        return nil
    }

    private func focusedUIElement(for pid: pid_t) -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
           let focusedRef,
           CFGetTypeID(focusedRef) == AXUIElementGetTypeID() {
            return (focusedRef as! AXUIElement)
        }

        let appElement = AXUIElementCreateApplication(pid)
        var appFocusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &appFocusedRef) == .success,
           let appFocusedRef,
           CFGetTypeID(appFocusedRef) == AXUIElementGetTypeID() {
            return (appFocusedRef as! AXUIElement)
        }
        return nil
    }

    private func readStringAttribute(_ attr: CFString, from element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr, &ref) == .success else { return nil }
        return ref as? String
    }

    private func readTextValue(from element: AXUIElement) -> String? {
        var valueRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valueRef)
        guard status == .success else { return nil }
        return valueRef as? String
    }

    private func readSelectedRange(from element: AXUIElement) -> CFRange? {
        var rangeRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef)
        guard status == .success,
              let rangeRef,
              CFGetTypeID(rangeRef) == AXValueGetTypeID() else {
            return nil
        }
        var range = CFRange()
        guard AXValueGetValue(rangeRef as! AXValue, .cfRange, &range) else { return nil }
        return range
    }
}
