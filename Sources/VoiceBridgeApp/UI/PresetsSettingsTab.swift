import SwiftUI
import VoiceBridgeCore

public struct PresetsSettingsTab: View {
    @Binding var draftConfig: AppConfig
    @Binding var selectedPresetId: UUID?
    let onSave: () -> Void

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("语言预设与专业词表")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .padding(.top, 6)

                quickAddCard
                presetEditorCard
                glossaryCard
            }
            .padding(20)
        }
    }

    private var quickAddCard: some View {
        SettingsCard(title: "一键添加更多语种", subtitle: "随时扩展日语、法语、韩语、西班牙语或英德互译") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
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
                                Image(systemName: "plus.circle.fill")
                                    .foregroundColor(.accentColor)
                                Text(template.name)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.05), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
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
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(isActive ? .white : .accentColor)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule().fill(isActive ? Color.accentColor : Color.accentColor.opacity(0.14))
                                    )
                                Text(preset.name)
                                    .font(.system(size: 12, weight: isEditing ? .semibold : .regular))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isEditing ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.03))
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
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
                        .controlSize(.small)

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
                        .controlSize(.small)
                        .disabled(draftConfig.presets.count <= 1)
                    }
                    .padding(.top, 4)
                }
                .frame(width: 195)

                Divider()

                if let idx = draftConfig.presets.firstIndex(where: { $0.id == selectedPresetId }) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            TextField("预设名称", text: $draftConfig.presets[idx].name)
                                .textFieldStyle(.roundedBorder)
                            TextField("短标签", text: $draftConfig.presets[idx].shortLabel)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 82)
                        }
                        HStack(spacing: 8) {
                            TextField("源语言（英文）", text: $draftConfig.presets[idx].sourceLanguage)
                                .textFieldStyle(.roundedBorder)
                            TextField("目标语言（英文）", text: $draftConfig.presets[idx].targetLanguage)
                                .textFieldStyle(.roundedBorder)
                        }
                        Toggle("自动双向互译（检测源语言自动反向翻译）", isOn: $draftConfig.presets[idx].isBidirectional)
                            .font(.system(size: 12))

                        Text("语气与风格要求（如商务邮件、德语正式 Sie、技术文档）")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        TextEditor(text: $draftConfig.presets[idx].toneInstruction)
                            .font(.system(size: 12.5))
                            .frame(height: 68)
                            .padding(4)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.12)))

                        HStack(spacing: 8) {
                            Button("设为当前预设并保存") {
                                draftConfig.activePresetId = draftConfig.presets[idx].id
                                onSave()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("保存修改") { onSave() }
                                .controlSize(.small)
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
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: $draftConfig.glossaryTerms)
                    .font(.system(size: 12.5, design: .monospaced))
                    .frame(height: 66)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
                Button("保存术语词表") { onSave() }
                    .controlSize(.small)
            }
        }
    }
}
