import SwiftUI
import VoiceBridgeCore

public enum SettingsSection: String, CaseIterable, Identifiable {
    case overview
    case api
    case presets
    case hotkeys
    case history

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: return "总览与试译"
        case .api: return "模型与 API"
        case .presets: return "语言与词表"
        case .hotkeys: return "快捷键与豆包"
        case .history: return "翻译历史"
        }
    }

    public var icon: String {
        switch self {
        case .overview: return "sparkles.rectangle.stack.fill"
        case .api: return "cpu.fill"
        case .presets: return "globe.asia.australia.fill"
        case .hotkeys: return "keyboard.fill"
        case .history: return "clock.arrow.circlepath"
        }
    }

    public var badgeColor: Color {
        switch self {
        case .overview: return Color(red: 0.30, green: 0.42, blue: 0.96)
        case .api: return Color(red: 0.56, green: 0.32, blue: 0.92)
        case .presets: return Color(red: 0.10, green: 0.68, blue: 0.78)
        case .hotkeys: return Color(red: 0.95, green: 0.52, blue: 0.16)
        case .history: return Color(red: 0.24, green: 0.68, blue: 0.42)
        }
    }
}

public struct SettingsCard<Content: View>: View {
    let title: String?
    let subtitle: String?
    @ViewBuilder let content: Content

    public init(title: String? = nil, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }
}

public struct SettingsView: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator

    @State private var selectedSection: SettingsSection = .overview
    @State private var draftConfig: AppConfig
    @State private var apiKeyInput: String
    @State private var selectedPresetId: UUID?

    public init(coordinator: VoiceBridgeCoordinator, initialSection: SettingsSection = .overview) {
        self.coordinator = coordinator
        _selectedSection = State(initialValue: initialSection)
        _draftConfig = State(initialValue: coordinator.config)
        _apiKeyInput = State(initialValue: coordinator.loadAPIKey(for: coordinator.config))
        _selectedPresetId = State(initialValue: coordinator.config.activePresetId)
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailContent
        }
        .frame(width: 790, height: 550)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: coordinator.config) { latest in
            if draftConfig != latest {
                draftConfig = latest
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 11) {
                BrandLogoView(size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text("VoiceBridge")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("豆包语音翻译伴侣")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 28)
            .padding(.bottom, 14)

            ForEach(SettingsSection.allCases) { section in
                let isSelected = selectedSection == section
                Button {
                    selectedSection = section
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(section.badgeColor)
                            Image(systemName: section.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 24, height: 24)

                        Text(section.title)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? .primary : .secondary)

                        Spacer()

                        if section == .hotkeys && !coordinator.isHotkeyEngineReady {
                            Circle().fill(.orange).frame(width: 7, height: 7)
                        }
                        if section == .api && apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Circle().fill(.yellow).frame(width: 7, height: 7)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(coordinator.isAccessibilityGranted ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(coordinator.isAccessibilityGranted ? "监听已就绪" : "等待权限授权")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                Text("v0.4 · 原生 Apple Silicon")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary.opacity(0.75))
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
        .padding(.horizontal, 10)
        .frame(width: 204)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedSection {
        case .overview:
            OverviewSettingsTab(
                coordinator: coordinator,
                draftConfig: $draftConfig,
                onSave: persistConfig,
                onJumpToSection: { selectedSection = $0 }
            )
        case .api:
            APISettingsTab(
                coordinator: coordinator,
                draftConfig: $draftConfig,
                apiKeyInput: $apiKeyInput,
                onSave: persistConfig
            )
        case .presets:
            PresetsSettingsTab(
                draftConfig: $draftConfig,
                selectedPresetId: $selectedPresetId,
                onSave: persistConfig
            )
        case .hotkeys:
            HotkeysSettingsTab(
                coordinator: coordinator,
                draftConfig: $draftConfig,
                onSave: persistConfig
            )
        case .history:
            HistorySettingsTab(coordinator: coordinator)
        }
    }

    private func persistConfig() {
        coordinator.saveConfig(draftConfig)
    }
}
