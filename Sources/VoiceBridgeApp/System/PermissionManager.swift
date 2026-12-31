import ApplicationServices
import AppKit
import Foundation

public enum PermissionManager {
    public static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.voicebridge.app"

    public static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    public static var isInputMonitoringGranted: Bool {
        CGPreflightListenEventAccess()
    }

    public static var allPermissionsGranted: Bool {
        isAccessibilityGranted && isInputMonitoringGranted
    }

    public static var isRunningFromApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    public static var isKarabinerRuleInstalled: Bool {
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/karabiner/karabiner.json")
        guard let content = try? String(contentsOf: path, encoding: .utf8) else {
            return false
        }
        return content.contains("VoiceBridge") || content.contains("\"f19\"")
    }

    @discardableResult
    public static func requestAccessibilityPrompt() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    public static func requestInputMonitoringPrompt() -> Bool {
        CGRequestListenEventAccess()
    }

    /// Resets stale TCC Accessibility entry (common after ad-hoc rebuilds) and re-opens the System Settings pane.
    @discardableResult
    public static func resetStaleAccessibilityPermission() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "Accessibility", bundleIdentifier]
        do {
            try process.run()
            process.waitUntilExit()
            _ = requestAccessibilityPrompt()
            openAccessibilitySettings()
            return process.terminationStatus == 0
        } catch {
            openAccessibilitySettings()
            return false
        }
    }

    public static func openAccessibilitySettings() {
        openPrivacyPane("Privacy_Accessibility")
    }

    public static func openInputMonitoringSettings() {
        openPrivacyPane("Privacy_ListenEvent")
    }

    private static func openPrivacyPane(_ anchor: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
