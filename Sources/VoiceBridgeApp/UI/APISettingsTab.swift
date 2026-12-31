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
        GridItem(.flexible(), spacing: 8)
    ]

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("模型与 API")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .padding(.top, 6)

                SettingsCard(title: "一键填充常用服务商", subtitle: "点击下方卡片自动填入推荐接口地址与低延迟模型") {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(ProviderTemplate.all) { template in
                            let isActive = draftConfig.baseURL.hasPrefix(template.baseURL)
                            Button {
                                draftConfig.providerKind = template.kind
                                draftConfig.baseURL = template.baseURL
                                draftConfig.modelName = template.defaultModel
                                apiKeyInput = coordinator.loadAPIKey(for: draftConfig)
                                onSave()
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(template.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundColor(.primary)
                                        Text(template.defaultModel)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if isActive {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.accentColor)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(isActive ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .stroke(isActive ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                SettingsCard(title: "接口与密钥", subtitle: "API Key 加密保存在 macOS 钥匙串（Keychain），不写入任何明文文件") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("接口协议", selection: $draftConfig.providerKind) {
                            ForEach(APIProviderKind.allCases, id: \.self) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: draftConfig.providerKind) { _ in
                            apiKeyInput = coordinator.loadAPIKey(for: draftConfig)
                            onSave()
                        }

                        labeledField("Base URL（支持中转站地址）") {
                            TextField("https://api.deepseek.com/v1", text: $draftConfig.baseURL)
                                .textFieldStyle(.roundedBorder)
                        }

                        labeledField("模型名称（Model）") {
                            TextField("deepseek-chat", text: $draftConfig.modelName)
                                .textFieldStyle(.roundedBorder)
                        }

                        labeledField("API Key") {
                            SecureField("输入 API Key，点击下方保存", text: $apiKeyInput)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("翻译自由度（Temperature）：\(String(format: "%.1f", draftConfig.temperature))")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.secondary)
                                Slider(value: $draftConfig.temperature, in: 0...0.8, step: 0.1)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("请求超时：\(Int(draftConfig.requestTimeoutSeconds)) 秒")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.secondary)
                                Slider(value: $draftConfig.requestTimeoutSeconds, in: 5...30, step: 1)
                            }
                        }

                        Divider()

                        Toggle("极速翻译模式（自动关闭 GLM / Gemini / 豆包深度思考链，显著提速）", isOn: Binding(
                            get: { draftConfig.disableModelThinking },
                            set: { draftConfig.disableModelThinking = $0; onSave() }
                        ))
                        .font(.system(size: 12))

                        Toggle("HUD 实时流式预览译文（边生成边显示，体感更快）", isOn: Binding(
                            get: { draftConfig.enableStreamingPreview },
                            set: { draftConfig.enableStreamingPreview = $0; onSave() }
                        ))
                        .font(.system(size: 12))

                        HStack(spacing: 10) {
                            Button("保存配置与密钥") {
                                saveAPIAndConfig()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.27, green: 0.35, blue: 0.86))

                            Button(isTestingAPI ? "测试中…" : "测试连接与测速") {
                                runConnectionTest()
                            }
                            .disabled(isTestingAPI)

                            if !testStatusMessage.isEmpty {
                                Text(testStatusMessage)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(testStatusMessage.hasPrefix("✓") ? .green : .red)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(20)
        }
    }

    private func labeledField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.secondary)
            content()
        }
    }

    private func saveAPIAndConfig() {
        onSave()
        do {
            try coordinator.saveAPIKey(apiKeyInput, for: draftConfig)
            testStatusMessage = "✓ 配置与密钥已安全保存（按服务商独立存储）"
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
