import SwiftUI
import VoiceBridgeCore

public struct APISettingsTab: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    @Binding var draftConfig: AppConfig
    @Binding var apiKeyInput: String
    let onSave: () -> Void

    @State private var testStatusMessage: String = ""
    @State private var isTestingAPI = false

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private var providerCards: [ProviderTemplate] {
        ProviderTemplate.all + [
            ProviderTemplate(
                id: "custom-relay",
                name: "自定义 / 中转站",
                kind: .openAICompatible,
                baseURL: "https://api.openai.com/v1",
                defaultModel: "gpt-4o-mini"
            )
        ]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("模型与 API")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                    .padding(.top, 4)

                SettingsCard(title: "一键切换常用服务商", subtitle: "按服务商独立加密保存 Key，随时切换不覆盖") {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(providerCards) { template in
                            let isCustom = template.id == "custom-relay"
                            let matchesKnown = ProviderTemplate.all.contains { draftConfig.baseURL.hasPrefix($0.baseURL) }
                            let isActive = isCustom ? !matchesKnown : draftConfig.baseURL.hasPrefix(template.baseURL)
                            Button {
                                if isCustom {
                                    draftConfig.providerKind = .openAICompatible
                                } else {
                                    draftConfig.providerKind = template.kind
                                    draftConfig.baseURL = template.baseURL
                                    draftConfig.modelName = template.defaultModel
                                }
                                apiKeyInput = coordinator.loadAPIKey(for: draftConfig)
                                onSave()
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(template.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(isActive ? VBTheme.textPrimary : VBTheme.textSecondary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if isActive {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(VBTheme.accentIce)
                                        }
                                    }
                                    Text(isCustom ? "OpenAI Compatible" : template.defaultModel)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(VBTheme.textTertiary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isActive ? VBTheme.surfaceElevated : VBTheme.inputWell)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(isActive ? VBTheme.activeRimGradient : VBTheme.rimGradient, lineWidth: isActive ? 1.0 : 0.7)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                SettingsCard(title: "接口与密钥", subtitle: "API Key 加密保存在 macOS 钥匙串（Keychain），不写入任何明文文件") {
                    VStack(alignment: .leading, spacing: 11) {
                        HStack(spacing: 8) {
                            ForEach(APIProviderKind.allCases, id: \.self) { kind in
                                let selected = draftConfig.providerKind == kind
                                Button {
                                    draftConfig.providerKind = kind
                                    apiKeyInput = coordinator.loadAPIKey(for: draftConfig)
                                    onSave()
                                } label: {
                                    Text(kind.displayName)
                                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                        .foregroundColor(selected ? Color(red: 0.05, green: 0.06, blue: 0.08) : VBTheme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(selected ? Color.white.opacity(0.94) : VBTheme.inputWell)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .stroke(Color.white.opacity(selected ? 0.2 : 0.08), lineWidth: 0.7)
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        labeledField("Base URL（支持中转站地址）") {
                            TextField("https://api.deepseek.com/v1", text: $draftConfig.baseURL)
                                .vbTextField()
                        }

                        HStack(spacing: 10) {
                            labeledField("模型名称（Model）") {
                                TextField("deepseek-chat", text: $draftConfig.modelName)
                                    .vbTextField()
                            }
                            labeledField("API Key") {
                                SecureField("输入 API Key，点击保存", text: $apiKeyInput)
                                    .vbTextField()
                            }
                        }

                        HStack(spacing: 18) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("翻译自由度（Temperature）：\(String(format: "%.1f", draftConfig.temperature))")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(VBTheme.textSecondary)
                                Slider(value: $draftConfig.temperature, in: 0...0.8, step: 0.1)
                                    .tint(VBTheme.accentIce)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("请求超时：\(Int(draftConfig.requestTimeoutSeconds)) 秒")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(VBTheme.textSecondary)
                                Slider(value: $draftConfig.requestTimeoutSeconds, in: 5...30, step: 1)
                                    .tint(VBTheme.accentIce)
                            }
                        }

                        Divider().opacity(0.2)

                        HStack {
                            Text("极速翻译模式（自动关闭 GLM / Gemini / 豆包深度思考链，提速 2–4 倍）")
                                .font(.system(size: 12))
                                .foregroundColor(VBTheme.textPrimary.opacity(0.92))
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { draftConfig.disableModelThinking },
                                set: { draftConfig.disableModelThinking = $0; onSave() }
                            ))
                            .toggleStyle(.switch)
                            .tint(VBTheme.accentIce)
                            .controlSize(.small)
                            .labelsHidden()
                        }

                        HStack(spacing: 10) {
                            Button("保存配置与密钥") {
                                saveAPIAndConfig()
                            }
                            .buttonStyle(VBPrimaryButtonStyle(compact: true))

                            Button(isTestingAPI ? "测试中…" : "测试连接与测速") {
                                runConnectionTest()
                            }
                            .buttonStyle(VBSecondaryButtonStyle(compact: true))
                            .disabled(isTestingAPI)

                            if !testStatusMessage.isEmpty {
                                Text(testStatusMessage)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(testStatusMessage.hasPrefix("✓") ? VBTheme.success : VBTheme.danger)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(22)
        }
    }

    private func labeledField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(VBTheme.textTertiary)
            content()
        }
    }

    private func saveAPIAndConfig() {
        onSave()
        do {
            try coordinator.saveAPIKey(apiKeyInput, for: draftConfig)
            testStatusMessage = "✓ 配置与密钥已安全保存"
        } catch {
            testStatusMessage = "⚠ 钥匙串保存失败：\(error.localizedDescription)"
        }
    }

    private func runConnectionTest() {
        saveAPIAndConfig()
        isTestingAPI = true
        testStatusMessage = ""

        let testConfig = draftConfig
        let testKey = apiKeyInput
        Task {
            defer { isTestingAPI = false }
            do {
                let result = try await coordinator.testAPIConnection(config: testConfig, apiKey: testKey)
                testStatusMessage = "✓ 连接正常（\(result.latencyMs) ms）→ \(result.output)"
            } catch {
                testStatusMessage = "⚠ \(error.localizedDescription)"
            }
        }
    }
}
