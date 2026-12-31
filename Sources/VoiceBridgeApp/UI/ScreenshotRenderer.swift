import AppKit
import SwiftUI
import VoiceBridgeCore

/// Renders deterministic, sanitized 2x Retina documentation screenshots directly from
/// VoiceBridge's real SwiftUI views & pure-vector VectorWavePillView using Doubao-aligned Light/Dark themes.
@MainActor
public enum ScreenshotRenderer {
    public static func renderAll(to outputDirectory: String) throws {
        let dirURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let demoCoordinator = makeDemoCoordinator()

        try renderSwiftUIView(
            heroBannerView(),
            size: NSSize(width: 960, height: 280),
            appearance: .aqua,
            to: dirURL.appendingPathComponent("hero-banner.png")
        )

        try renderSwiftUIView(
            orbShowcaseView(),
            size: NSSize(width: 820, height: 250),
            appearance: .aqua,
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
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 22, y: 10)
        .padding(28)
        .background(lightBackdropGradient)

        try renderSwiftUIView(
            popoverCard,
            size: NSSize(width: 416, height: 598),
            appearance: .aqua,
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

    private static var lightBackdropGradient: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.91, green: 0.94, blue: 0.99),
                    Color(red: 0.95, green: 0.96, blue: 0.99),
                    Color(red: 0.90, green: 0.93, blue: 0.98)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [
                    Color(red: 0.31, green: 0.52, blue: 1.0).opacity(0.14),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 520
            )
        }
    }

    private static func heroBannerView() -> some View {
        ZStack {
            lightBackdropGradient
            HStack(spacing: 28) {
                BrandLogoView(size: 108)
                VStack(alignment: .leading, spacing: 10) {
                    Text("VoiceBridge")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundColor(Color(red: 0.063, green: 0.094, blue: 0.157))
                    Text("豆包语音输入法的原生感多语言伴侣 · 说中文，整理后自动直出地道英文 / 德文")
                        .font(.system(size: 16.5, weight: .medium))
                        .foregroundColor(Color(red: 0.212, green: 0.255, blue: 0.325).opacity(0.85))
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
        HStack(spacing: 0) {
            // Left half: Light Mode (matching Doubao's white frosted bar + #4F84FF blue)
            ZStack {
                Color(red: 0.955, green: 0.962, blue: 0.978)
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        WavePillPreviewCell(mode: .listening(label: "EN", compatible: false), dark: false, caption: nil)

                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(red: 0.310, green: 0.518, blue: 1.0))
                                .frame(width: 8, height: 8)
                            Text("豆包语音输入条")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(Color(red: 0.063, green: 0.094, blue: 0.157))
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 38)
                        .background(
                            Capsule()
                                .fill(Color.white)
                                .overlay(Capsule().stroke(Color.black.opacity(0.08), lineWidth: 0.8))
                        )
                        .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
                    }

                    HStack(spacing: 18) {
                        WavePillPreviewCell(mode: .translating(label: "EN"), dark: false, caption: "整理 / 翻译中")
                        WavePillPreviewCell(mode: .success(label: "EN", latencyMs: 420), dark: false, caption: "已原地替换")
                    }
                }
            }

            // Right half: Dark Mode (matching Doubao's dark bar + #5B8CFF blue)
            ZStack {
                Color(red: 0.095, green: 0.098, blue: 0.112)
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        WavePillPreviewCell(mode: .listening(label: "EN", compatible: false), dark: true, caption: nil)

                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(red: 0.357, green: 0.549, blue: 1.0))
                                .frame(width: 8, height: 8)
                            Text("豆包语音输入条")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.92))
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 38)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.145, green: 0.149, blue: 0.161))
                                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.8))
                        )
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    }

                    HStack(spacing: 18) {
                        WavePillPreviewCell(mode: .translating(label: "EN"), dark: true, caption: "整理 / 翻译中")
                        WavePillPreviewCell(mode: .success(label: "EN", latencyMs: 420), dark: true, caption: "已原地替换")
                    }
                }
            }
        }
    }

    private static func pill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
            .foregroundColor(Color(red: 0.310, green: 0.518, blue: 1.0))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.85))
                    .overlay(Capsule().stroke(Color(red: 0.310, green: 0.518, blue: 1.0).opacity(0.22), lineWidth: 0.8))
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
                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 22, y: 10)
            .padding(28)
            .background(lightBackdropGradient)

        try renderSwiftUIView(framed, size: NSSize(width: 866, height: 616), appearance: .aqua, to: url)
    }

    private static func renderSwiftUIView<V: View>(
        _ view: V,
        size: NSSize,
        appearance: NSAppearance.Name,
        to url: URL
    ) throws {
        let nsAppearance = NSAppearance(named: appearance)
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = nsAppearance

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = nsAppearance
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
    let dark: Bool
    let caption: String?

    var body: some View {
        let width = VectorWavePillView.preferredWidth(for: mode)
        VStack(spacing: 7) {
            WavePillRepresentable(mode: mode, dark: dark)
                .frame(width: width, height: 32)
                .shadow(color: Color.black.opacity(dark ? 0.35 : 0.11), radius: 10, y: 4)
            if let caption {
                Text(caption)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(dark ? Color.white.opacity(0.65) : Color(red: 0.212, green: 0.255, blue: 0.325).opacity(0.75))
            }
        }
    }
}

private struct WavePillRepresentable: NSViewRepresentable {
    let mode: VectorWavePillView.Mode
    let dark: Bool

    func makeNSView(context: Context) -> VectorWavePillView {
        let w = VectorWavePillView.preferredWidth(for: mode)
        let v = VectorWavePillView(frame: NSRect(x: 0, y: 0, width: w, height: 32))
        v.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        v.setMode(mode)
        return v
    }

    func updateNSView(_ nsView: VectorWavePillView, context: Context) {
        nsView.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        nsView.setMode(mode)
    }
}

private struct DemoSecretStore: SecretStore {
    func saveSecret(_ secret: String, for account: String) throws {}
    func loadSecret(for account: String) -> String? { "sk-demo-placeholder-key" }
    func deleteSecret(for account: String) throws {}
}
