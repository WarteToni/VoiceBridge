import AppKit
import CoreGraphics
import Foundation

public struct PasteboardSnapshot {
    public let items: [[NSPasteboard.PasteboardType: Data]]
}

@MainActor
public final class PasteboardService {
    private static let keyCodeZ: CGKeyCode = 6
    private static let keyCodeC: CGKeyCode = 8
    private static let keyCodeV: CGKeyCode = 9
    private static let copyPollIntervalNs: UInt64 = 20_000_000
    private static let copyMaxPolls = 15
    public nonisolated static let defaultRestoreDelayMs = 350

    public init() {}

    public func captureSnapshot() -> PasteboardSnapshot {
        let pasteboard = NSPasteboard.general
        let archived: [[NSPasteboard.PasteboardType: Data]] = (pasteboard.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }
        return PasteboardSnapshot(items: archived)
    }

    public func restoreSnapshot(_ snapshot: PasteboardSnapshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return }

        let restoredItems: [NSPasteboardItem] = snapshot.items.compactMap { entry in
            guard !entry.isEmpty else { return nil }
            let item = NSPasteboardItem()
            for (type, data) in entry {
                item.setData(data, forType: type)
            }
            return item
        }
        if !restoredItems.isEmpty {
            pasteboard.writeObjects(restoredItems)
        }
    }

    public func writeAndPaste(
        _ text: String,
        restoreSnapshot existingSnapshot: PasteboardSnapshot? = nil,
        shouldRestoreClipboard: Bool = true,
        restoreDelayMs: Int = PasteboardService.defaultRestoreDelayMs
    ) {
        let snapshot = existingSnapshot ?? (shouldRestoreClipboard ? captureSnapshot() : nil)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let expectedChangeCount = pasteboard.changeCount

        sendCommandKey(Self.keyCodeV)

        guard shouldRestoreClipboard, let snapshot else { return }
        let delay = DispatchTimeInterval.milliseconds(restoreDelayMs)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard NSPasteboard.general.changeCount == expectedChangeCount else { return }
            self?.restoreSnapshot(snapshot)
        }
    }

    public func copyCurrentSelection() async -> (text: String?, snapshot: PasteboardSnapshot) {
        let pasteboard = NSPasteboard.general
        let snapshot = captureSnapshot()
        let beforeCount = pasteboard.changeCount

        sendCommandKey(Self.keyCodeC)

        for _ in 0..<Self.copyMaxPolls {
            try? await Task.sleep(nanoseconds: Self.copyPollIntervalNs)
            if pasteboard.changeCount != beforeCount {
                let copied = pasteboard.string(forType: .string)
                return (copied, snapshot)
            }
        }

        restoreSnapshot(snapshot)
        return (nil, snapshot)
    }

    public func copyPlainText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    public func sendUndoCommand() {
        sendCommandKey(Self.keyCodeZ)
    }

    private func sendCommandKey(_ keyCode: CGKeyCode) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.setIntegerValueField(.eventSourceUserData, value: HotkeyEventConstants.syntheticEventTag)
        keyUp.setIntegerValueField(.eventSourceUserData, value: HotkeyEventConstants.syntheticEventTag)

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
