import SwiftUI
import VoiceBridgeCore

public struct PresetsSettingsTab: View {
    @Binding var draftConfig: AppConfig
    @Binding var selectedPresetId: UUID?
    let onSave: () -> Void

    private let quickColumns = [
        GridItem(.flexible(), spacing: 7),
        GridItem(.flexible(), spacing: 7),
        GridItem(.flexible(), spacing: 7)
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("语言预设与专业词表")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                    .padding(.top, 4)

                quickAddCard
                presetEditorCard
                glossaryCard
            }
            .padding(22)
        }
    }

    private var quickAddCard: some View {
        SettingsCard(title: "一键添加更多语种", subtitle: "随时扩展日语、法语、韩语、西班牙语或英德互译") {
            LazyVGrid(columns: quickColumns, alignment: .leading, spacing: 7) {
                ForEach(TranslationPreset.quickAddTemplates) { template in
                    Button {
                        let copy = TranslationPreset(
                            name: template.name,
                            shortLabel: template.shortLabel,
                            sourceLanguage: template.sourceLanguage,
                            targetLanguage: template.targetLanguage,
                            isBidirectional: template.isBidirectional,
                            toneInstruction: template.toneInstruction
                        )
                        draftConfig.presets.append(copy)
                        selectedPresetId = copy.id
                        onSave()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(VBTheme.accentIce)
                            Text(template.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(VBTheme.textPrimary.opacity(0.9))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(VBTheme.inputWell)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.7))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var presetEditorCard: some View {
        SettingsCard(title: "已配置预设（共 \(draftConfig.presets.count) 个）") {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(draftConfig.presets) { preset in
                        let isEditing = preset.id == selectedPresetId
                        let isActive = preset.id == draftConfig.activePresetId
                        Button {
                            selectedPresetId = preset.id
                        } label: {
                            HStack(spacing: 8) {
                                Text(preset.shortLabel)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(isActive ? Color(red: 0.05, green: 0.06, blue: 0.08) : VBTheme.accentSoft)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule().fill(isActive ? Color.white : VBTheme.accentIce.opacity(0.14))
                                    )
                                Text(preset.name)
                                    .font(.system(size: 12, weight: isEditing ? .semibold : .regular))
                                    .foregroundColor(isEditing ? VBTheme.textPrimary : VBTheme.textSecondary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7.5)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isEditing ? VBTheme.surfaceElevated : VBTheme.inputWell)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .stroke(isEditing ? VBTheme.activeRimGradient : VBTheme.rimGradient, lineWidth: isEditing ? 0.9 : 0.6)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 7) {
                        Button("+ 自定义") {
                            let custom = TranslationPreset(
                                name: "自定义语言",
                                shortLabel: "NEW",
                                sourceLanguage: "Simplified Chinese",
                                targetLanguage: "English",
                                isBidirectional: true,
                                toneInstruction: ""
                            )
                            draftConfig.presets.append(custom)
                            selectedPresetId = custom.id
                            onSave()
                        }
                        .buttonStyle(VBSecondaryButtonStyle(compact: true))

                        Button("删除") {
                            guard draftConfig.presets.count > 1, let id = selectedPresetId else { return }
                            draftConfig.presets.removeAll { $0.id == id }
                            selectedPresetId = draftConfig.presets.first?.id
                            if !draftConfig.presets.contains(where: { $0.id == draftConfig.activePresetId }),
                               let first = draftConfig.presets.first {
                                draftConfig.activePresetId = first.id
                            }
                            onSave()
                        }
                        .buttonStyle(VBSecondaryButtonStyle(compact: true))
                        .disabled(draftConfig.presets.count <= 1)
                    }
                    .padding(.top, 4)
                }
                .frame(width: 218)

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 1)

                if let idx = draftConfig.presets.firstIndex(where: { $0.id == selectedPresetId }) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            TextField("预设名称", text: $draftConfig.presets[idx].name)
                                .vbTextField()
                            TextField("短标", text: $draftConfig.presets[idx].shortLabel)
                                .vbTextField()
                                .frame(width: 78)
                        }
                        HStack(spacing: 8) {
                            TextField("源语言（英文）", text: $draftConfig.presets[idx].sourceLanguage)
                                .vbTextField()
                            TextField("目标语言（英文）", text: $draftConfig.presets[idx].targetLanguage)
                                .vbTextField()
                        }
                        HStack {
                            Text("自动双向互译（检测源语言自动反向翻译）")
                                .font(.system(size: 12))
                                .foregroundColor(VBTheme.textSecondary)
                            Spacer()
                            Toggle("", isOn: $draftConfig.presets[idx].isBidirectional)
                                .toggleStyle(.switch)
                                .tint(VBTheme.accentIce)
                                .controlSize(.small)
                                .labelsHidden()
                        }

                        Text("语气与风格要求（商务邮件、德语正式 Sie、技术文档等）")
                            .font(.system(size: 11))
                            .foregroundColor(VBTheme.textTertiary)
                        TextEditor(text: $draftConfig.presets[idx].toneInstruction)
                            .font(.system(size: 12))
                            .foregroundColor(VBTheme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(height: 66)
                            .padding(7)
                            .background(VBTheme.inputWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 0.7))

                        HStack(spacing: 8) {
                            Button("设为当前预设并保存") {
                                draftConfig.activePresetId = draftConfig.presets[idx].id
                                onSave()
                            }
                            .buttonStyle(VBPrimaryButtonStyle(compact: true))

                            Button("保存修改") { onSave() }
                                .buttonStyle(VBSecondaryButtonStyle(compact: true))
                        }
                    }
                }
            }
        }
    }

    private var glossaryCard: some View {
        SettingsCard(
            title: "全局术语词表（写邮件与专业沟通推荐）",
            subtitle: "每行一条固定译法，所有预设共享。例如：大模型 -> LLM 或 季度复盘 -> QBR"
        ) {
            VStack(alignment: .leading, spacing: 9) {
                TextEditor(text: $draftConfig.glossaryTerms)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(VBTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(height: 64)
                    .padding(7)
                    .background(VBTheme.inputWell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.09), lineWidth: 0.7))
                Button("保存术语词表") { onSave() }
                    .buttonStyle(VBSecondaryButtonStyle(compact: true))
            }
        }
    }
}
