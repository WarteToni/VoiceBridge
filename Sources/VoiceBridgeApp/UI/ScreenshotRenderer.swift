import AppKit
import SwiftUI
import VoiceBridgeCore

/// Renders deterministic, sanitized 2x Retina documentation screenshots directly from
/// VoiceBridge's real SwiftUI views & pure-vector VectorOrbView using isolated demo data.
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

        try renderSwiftUIView(
            orbShowcaseView(),
            size: NSSize(width: 820, height: 240),
            to: dirURL.appendingPathComponent("orb-showcase.png")
        )

        let popoverCard = MenuBarPopoverView(
            coordinator: demoCoordinator,
            onOpenSettings: {},
            onClosePopover: {},
            onQuit: {}
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(VBTheme.rimGradient, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        .padding(28)
        .background(backdropGradient)

        try renderSwiftUIView(
            popoverCard,
            size: NSSize(width: 416, height: 598),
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
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.045, green: 0.050, blue: 0.068),
                    Color(red: 0.070, green: 0.082, blue: 0.115),
                    Color(red: 0.048, green: 0.055, blue: 0.078)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    VBTheme.accentIce.opacity(0.14),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 540
            )
        }
    }

    private static func heroBannerView() -> some View {
        ZStack {
            backdropGradient
            HStack(spacing: 28) {
                BrandLogoView(size: 108)
                VStack(alignment: .leading, spacing: 10) {
                    Text("VoiceBridge")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("豆包语音输入法的多语言翻译伴侣 · 说中文，整理后自动直出地道英文 / 德文")
                        .font(.system(size: 16.5, weight: .medium))
                        .foregroundColor(VBTheme.textSecondary)
                    HStack(spacing: 8) {
                        pill("macOS Native Swift")
                        pill("右⇧+右⌘ 直译外语")
                        pill("微信 4.x 兼容")
                        pill("⌥+R 一键救场")
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }
            .padding(.horizontal, 48)
        }
    }

    private static func orbShowcaseView() -> some View {
        ZStack {
            // Split light (WeChat-like) & dark canvas preview so the slim wave pill is audited on both
            HStack(spacing: 0) {
                Color(red: 0.94, green: 0.95, blue: 0.96)
                Color(red: 0.07, green: 0.075, blue: 0.095)
            }

            VStack(spacing: 26) {
                // Top showcase: VoiceBridge slim wave pill horizontally centered directly above Doubao's bar
                VStack(spacing: 8) {
                    WavePillPreviewCell(mode: .listening(label: "EN", compatible: false), caption: nil)

                    HStack(spacing: 8) {
                        Circle()
                            .fill(VBTheme.accentIce)
                            .frame(width: 8, height: 8)
                        Text("豆包语音输入条")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.88))
                    }
                    .padding(.horizontal, 22)
                    .frame(height: 38)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.09, green: 0.095, blue: 0.115).opacity(0.95))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.8))
                    )
                    .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                }

                // Bottom row: all 4 pure-vector slim wave pill states
                HStack(spacing: 26) {
                    WavePillPreviewCell(mode: .listening(label: "EN", compatible: false), caption: "聆听 · 精准", darkText: true)
                    WavePillPreviewCell(mode: .listening(label: "EN", compatible: true), caption: "聆听 · 微信兼容", darkText: true)
                    WavePillPreviewCell(mode: .translating(label: "EN"), caption: "整理 / 翻译中", darkText: false)
                    WavePillPreviewCell(mode: .success(label: "EN", latencyMs: 420), caption: "已原地替换", darkText: false)
                }
            }
        }
    }

    private static func pill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
            .foregroundColor(VBTheme.textPrimary.opacity(0.92))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.07))
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.8))
            )
    }

    private static func renderSettingsSnapshot(
        coordinator: VoiceBridgeCoordinator,
        section: SettingsSection,
        to url: URL
    ) throws {
        let framed = SettingsView(coordinator: coordinator, initialSection: section, isScreenshotDemo: true)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(VBTheme.rimGradient, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 24, y: 10)
            .padding(28)
            .background(backdropGradient)

        try renderSwiftUIView(framed, size: NSSize(width: 866, height: 616), to: url)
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

private struct WavePillPreviewCell: View {
    let mode: VectorWavePillView.Mode
    let caption: String?
    var darkText: Bool = false

    var body: some View {
        let width = VectorWavePillView.preferredWidth(for: mode)
        VStack(spacing: 8) {
            WavePillRepresentable(mode: mode)
                .frame(width: width, height: 32)
                .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
            if let caption {
                Text(caption)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(darkText ? Color(red: 0.22, green: 0.24, blue: 0.30) : VBTheme.textSecondary)
            }
        }
    }
}

private struct WavePillRepresentable: NSViewRepresentable {
    let mode: VectorWavePillView.Mode

    func makeNSView(context: Context) -> VectorWavePillView {
        let w = VectorWavePillView.preferredWidth(for: mode)
        let v = VectorWavePillView(frame: NSRect(x: 0, y: 0, width: w, height: 32))
        v.setMode(mode)
        return v
    }

    func updateNSView(_ nsView: VectorWavePillView, context: Context) {
        nsView.setMode(mode)
    }
}

private struct DemoSecretStore: SecretStore {
    func saveSecret(_ secret: String, for account: String) throws {}
    func loadSecret(for account: String) -> String? { "sk-demo-placeholder-key" }
    func deleteSecret(for account: String) throws {}
}
