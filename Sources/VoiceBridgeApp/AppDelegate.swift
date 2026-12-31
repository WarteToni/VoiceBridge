import AppKit
import SwiftUI
import VoiceBridgeCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var coordinator: VoiceBridgeCoordinator!
    private var settingsWindow: NSWindow?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfDuplicateInstanceRunning() {
            return
        }

        NSApp.setActivationPolicy(.accessory)

        coordinator = VoiceBridgeCoordinator()
        coordinator.onMenuStateChanged = { [weak self] in
            self?.updateStatusBarButton()
        }
        coordinator.onOpenSettingsRequested = { [weak self] in
            self?.openSettingsWindow()
        }

        setupStatusItem()
        setupPopover()
        coordinator.start()

        let missingKey = coordinator.loadAPIKey(for: coordinator.config).isEmpty
        if !coordinator.isHotkeyEngineReady || missingKey {
            openSettingsWindow()
        }
    }

    /// Prevents multiple copies (e.g. /Applications/VoiceBridge.app + dist/VoiceBridge.app)
    /// from fighting over global CGEventTap hooks and TCC Accessibility state.
    private func terminateIfDuplicateInstanceRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID }
        guard !others.isEmpty else { return false }

        // Prefer keeping the /Applications copy if this launch is from another path; otherwise activate existing.
        if !PermissionManager.isRunningFromApplications,
           let installed = others.first(where: { $0.bundleURL?.path.hasPrefix("/Applications/") == true }) {
            installed.activate(options: [])
            NSApp.terminate(nil)
            return true
        }

        // If this instance IS in /Applications, terminate older stray copies (like dist/VoiceBridge.app)
        if PermissionManager.isRunningFromApplications {
            for stray in others {
                stray.terminate()
            }
            return false
        }

        others.first?.activate(options: [])
        NSApp.terminate(nil)
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusBarButton()
    }

    private func setupPopover() {
        let contentView = MenuBarPopoverView(
            coordinator: coordinator,
            onOpenSettings: { [weak self] in self?.openSettingsWindow() },
            onClosePopover: { [weak self] in self?.popover.performClose(nil) },
            onQuit: { NSApp.terminate(nil) }
        )
        popover = NSPopover()
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: contentView)
    }

    private func updateStatusBarButton() {
        guard let button = statusItem?.button, let coordinator else { return }
        let hasWarning = !coordinator.isHotkeyEngineReady
        button.image = MenuBarIconFactory.makeTemplateIcon(hasWarning: hasWarning)

        let short = coordinator.config.activePreset.shortLabel
        let labelText = coordinator.config.isAutoTranslateEnabled ? short : "中/\(short)"
        let title = " \(labelText)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold),
            .baselineOffset: 0.5
        ]
        button.attributedTitle = NSAttributedString(string: title, attributes: attrs)
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            openSettingsWindow()
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            coordinator.refreshPermissions()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    @objc public func openSettingsWindow() {
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(coordinator: coordinator))
            let window = NSWindow(contentViewController: hosting)
            window.appearance = NSAppearance(named: .darkAqua)
            window.title = "VoiceBridge"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(calibratedRed: 0.067, green: 0.071, blue: 0.086, alpha: 1.0)
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.setContentSize(NSSize(width: 810, height: 560))
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }

        coordinator.refreshPermissions()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
