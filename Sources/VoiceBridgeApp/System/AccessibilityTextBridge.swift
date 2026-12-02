import AppKit
import ApplicationServices
import Foundation
import VoiceBridgeCore

public struct FocusedTextSnapshot {
    public let appPID: pid_t
    public let element: AXUIElement
    public let text: String
    public let selectedRange: CFRange?
}

@MainActor
public final class AccessibilityTextBridge {
    private var enabledManualAXPIDs: Set<pid_t> = []

    public init() {}

    /// Captures the currently focused editable text element's full string and caret offset
    /// right before Doubao starts voice recording. Never steals focus.
    public func captureFocusedSnapshot() -> FocusedTextSnapshot? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return nil
        }

        let pid = frontApp.processIdentifier
        enableManualAccessibilityIfNeeded(pid: pid)

        guard let element = focusedUIElement(for: pid),
              let text = readTextValue(from: element) else {
            return nil
        }

        let range = readSelectedRange(from: element)
        return FocusedTextSnapshot(appPID: pid, element: element, text: text, selectedRange: range)
    }

    /// Reads the latest text value from the captured element (or falls back to current focused element in same app).
    public func readLatestText(matching snapshot: FocusedTextSnapshot) -> (element: AXUIElement, text: String)? {
        if let text = readTextValue(from: snapshot.element) {
            return (snapshot.element, text)
        }
        if let current = focusedUIElement(for: snapshot.appPID),
           let text = readTextValue(from: current) {
            return (current, text)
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
    /// Returns true if the target control accepted the direct replacement.
    public func replaceSelectionDirectly(in element: AXUIElement, with replacement: String) -> Bool {
        let status = AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            replacement as CFTypeRef
        )
        return status == .success
    }

    // MARK: - Helpers

    private func enableManualAccessibilityIfNeeded(pid: pid_t) {
        guard !enabledManualAXPIDs.contains(pid) else { return }
        enabledManualAXPIDs.insert(pid)
        let appElement = AXUIElementCreateApplication(pid)
        // Enables full Accessibility text tree in Chromium, Chrome, Arc, Doubao Browser, Electron, VS Code, Slack, Feishu
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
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
