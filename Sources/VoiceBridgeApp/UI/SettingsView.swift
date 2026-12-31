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
        case .overview: return "sparkles"
        case .api: return "cpu"
        case .presets: return "globe"
        case .hotkeys: return "command"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

public struct SettingsView: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator

    @State private var selectedSection: SettingsSection = .overview
    @State private var draftConfig: AppConfig
    @State private var apiKeyInput: String
    @State private var selectedPresetId: UUID?
    private let isScreenshotDemo: Bool

    public init(
        coordinator: VoiceBridgeCoordinator,
        initialSection: SettingsSection = .overview,
        isScreenshotDemo: Bool = false
    ) {
        self.coordinator = coordinator
        self.isScreenshotDemo = isScreenshotDemo
        _selectedSection = State(initialValue: initialSection)
        _draftConfig = State(initialValue: coordinator.config)
        _apiKeyInput = State(initialValue: coordinator.loadAPIKey(for: coordinator.config))
        _selectedPresetId = State(initialValue: coordinator.config.activePresetId)
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 1)
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(VBTheme.canvas)
        }
        .frame(width: 810, height: 560)
        .background(VBTheme.canvas)
        .preferredColorScheme(.dark)
        .onChange(of: coordinator.config) { latest in
            if draftConfig != latest {
                draftConfig = latest
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 11) {
                BrandLogoView(size: 36)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("VoiceBridge")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                        .foregroundColor(VBTheme.textPrimary)
                    Text("豆包语音翻译伴侣")
                        .font(.system(size: 10.5))
                        .foregroundColor(VBTheme.textTertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 28)
            .padding(.bottom, 18)

            ForEach(SettingsSection.allCases) { section in
                let isSelected = selectedSection == section
                Button {
                    selectedSection = section
                } label: {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(isSelected ? VBTheme.accentIce : Color.clear)
                            .frame(width: 2.5, height: 14)

                        Image(systemName: section.icon)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? VBTheme.textPrimary : VBTheme.textTertiary)
                            .frame(width: 18)

                        Text(section.title)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                            .foregroundColor(isSelected ? VBTheme.textPrimary : VBTheme.textSecondary)

                        Spacer()

                        if section == .hotkeys && !coordinator.isHotkeyEngineReady {
                            Circle().fill(VBTheme.warning).frame(width: 6, height: 6)
                        }
                        if section == .api && apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Circle().fill(VBTheme.warning).frame(width: 6, height: 6)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8.5)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? VBTheme.surfaceElevated : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(isSelected ? Color.white.opacity(0.09) : Color.clear, lineWidth: 0.7)
                            )
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(coordinator.isHotkeyEngineReady ? VBTheme.success : VBTheme.warning)
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: (coordinator.isHotkeyEngineReady ? VBTheme.success : VBTheme.warning).opacity(0.55), radius: 3)
                    Text(coordinator.isHotkeyEngineReady ? "监听引擎就绪" : "等待辅助功能授权")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(VBTheme.textSecondary)
                }
                Text("v0.5 · Apple Silicon")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(VBTheme.textTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 10)
        .frame(width: 204)
        .background(VBTheme.sidebar)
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
                isScreenshotDemo: isScreenshotDemo,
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
