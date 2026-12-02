import AppKit
import SwiftUI
import VoiceBridgeCore

/// Renders deterministic, sanitized 2x Retina documentation screenshots directly from
/// VoiceBridge's real SwiftUI views using isolated demo data (zero Keychain or user data).
@MainActor
public enum ScreenshotRenderer {
    public static func renderAll(to outputDirectory: String) throws {
        let dirURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let demoCoordinator = makeDemoCoordinator()

        try renderSwiftUIView(
            heroBannerView(),
            size: NSSize(width: 960, height: 280),
            to: dirURL.appendingPathComponent("hero-banner.png")
        )

        let popoverCard = MenuBarPopoverView(
            coordinator: demoCoordinator,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {}
        )
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
        )
        .padding(28)
        .background(backdropGradient)

        try renderSwiftUIView(
            popoverCard,
            size: NSSize(width: 416, height: 590),
            to: dirURL.appendingPathComponent("menubar-popover.png")
        )

        try renderSettingsSnapshot(
            coordinator: demoCoordinator,
            section: .overview,
            to: dirURL.appendingPathComponent("settings-overview.png")
        )

        try renderSettingsSnapshot(
            coordinator: demoCoordinator,
            section: .api,
            to: dirURL.appendingPathComponent("settings-api.png")
        )

        try renderSettingsSnapshot(
            coordinator: demoCoordinator,
            section: .hotkeys,
            to: dirURL.appendingPathComponent("settings-hotkeys.png")
        )

        try renderSettingsSnapshot(
            coordinator: demoCoordinator,
            section: .presets,
            to: dirURL.appendingPathComponent("settings-presets.png")
        )
    }

    private static var backdropGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.11, green: 0.14, blue: 0.30),
                Color(red: 0.21, green: 0.24, blue: 0.56),
                Color(red: 0.32, green: 0.20, blue: 0.58)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private static func heroBannerView() -> some View {
        ZStack {
            backdropGradient
            HStack(spacing: 28) {
                BrandLogoView(size: 112)
                VStack(alignment: .leading, spacing: 10) {
                    Text("VoiceBridge")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("豆包语音输入法的多语言翻译伴侣 · 说中文，直出地道英文 / 德文")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                    HStack(spacing: 10) {
                        pill("macOS Native Swift")
                        pill("右⌥+右⌘ 纯中文")
                        pill("右⇧+右⌘ 直译外语")
                        pill("⌥+T 划词替换")
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }
            .padding(.horizontal, 48)
        }
    }

    private static func pill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.16))
                    .overlay(Capsule().stroke(Color.white.opacity(0.28), lineWidth: 1))
            )
    }

    private static func renderSettingsSnapshot(
        coordinator: VoiceBridgeCoordinator,
        section: SettingsSection,
        to url: URL
    ) throws {
        let framed = SettingsView(coordinator: coordinator, initialSection: section)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.32), radius: 22, y: 10)
            .padding(28)
            .background(backdropGradient)

        try renderSwiftUIView(framed, size: NSSize(width: 846, height: 606), to: url)
    }

    private static func renderSwiftUIView<V: View>(_ view: V, size: NSSize, to url: URL) throws {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = NSAppearance(named: .darkAqua)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        let scale = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width) * scale,
            pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "ScreenshotRenderer", code: 1)
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "ScreenshotRenderer", code: 2)
        }
        try png.write(to: url)
    }

    private static func makeDemoCoordinator() -> VoiceBridgeCoordinator {
        let suite = "com.voicebridge.screenshot.demo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let store = AppConfigStore(userDefaults: defaults)

        var cfg = AppConfig()
        cfg.isAutoTranslateEnabled = false
        cfg.providerKind = .openAICompatible
        cfg.baseURL = "https://api.deepseek.com/v1"
        cfg.modelName = "deepseek-chat"
        cfg.glossaryTerms = "大模型 -> LLM\n季度复盘 -> QBR"
        store.save(cfg)

        let coord = VoiceBridgeCoordinator(
            configStore: store,
            keychainStore: DemoSecretStore()
        )
        coord.applyDemoPreviewState()
        defaults.removePersistentDomain(forName: suite)
        return coord
    }
}

private struct DemoSecretStore: SecretStore {
    func saveSecret(_ secret: String, for account: String) throws {}
    func loadSecret(for account: String) -> String? { "sk-demo-placeholder-key" }
    func deleteSecret(for account: String) throws {}
}
