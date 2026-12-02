import AppKit
import Foundation

@MainActor
public final class ToastPanelController {
    private var panel: NSPanel?
    private var label: NSTextField?
    private var hideWorkItem: DispatchWorkItem?

    public init() {}

    public func show(message: String, durationSeconds: Double = 1.5) {
        hideWorkItem?.cancel()
        ensurePanel()

        guard let panel, let label else { return }
        label.stringValue = message
        label.sizeToFit()

        let width = max(200, min(440, label.frame.width + 44))
        let height: CGFloat = 40
        panel.setContentSize(NSSize(width: width, height: height))

        if let visibleFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            let x = visibleFrame.midX - width / 2
            let y = visibleFrame.maxY - 88
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }

        let item = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.18
                panel.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    panel.orderOut(nil)
                }
            })
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + durationSeconds, execute: item)
    }

    private func ensurePanel() {
        if panel != nil { return }

        let rect = NSRect(x: 0, y: 0, width: 240, height: 40)
        let panel = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true

        let effect = NSVisualEffectView(frame: rect)
        effect.autoresizingMask = [.width, .height]
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 20
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 1
        effect.layer?.borderColor = NSColor.white.withAlphaComponent(0.20).cgColor

        let text = NSTextField(labelWithString: "")
        text.font = .systemFont(ofSize: 13, weight: .semibold)
        text.alignment = .center
        text.translatesAutoresizingMaskIntoConstraints = false

        effect.addSubview(text)
        NSLayoutConstraint.activate([
            text.centerXAnchor.constraint(equalTo: effect.centerXAnchor),
            text.centerYAnchor.constraint(equalTo: effect.centerYAnchor),
            text.leadingAnchor.constraint(greaterThanOrEqualTo: effect.leadingAnchor, constant: 18),
            text.trailingAnchor.constraint(lessThanOrEqualTo: effect.trailingAnchor, constant: -18)
        ])

        panel.contentView = effect
        self.panel = panel
        self.label = text
    }
}
