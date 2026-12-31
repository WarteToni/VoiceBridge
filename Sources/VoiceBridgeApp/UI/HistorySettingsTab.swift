import SwiftUI
import VoiceBridgeCore

public struct HistorySettingsTab: View {
    @ObservedObject var coordinator: VoiceBridgeCoordinator
    @State private var searchQuery = ""

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private var filteredHistory: [HistoryItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return coordinator.history }
        return coordinator.history.filter {
            $0.sourceText.lowercased().contains(q)
                || ($0.translatedText?.lowercased().contains(q) ?? false)
                || $0.presetName.lowercased().contains(q)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("最近翻译历史")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(VBTheme.textPrimary)
                Spacer()
                if !coordinator.history.isEmpty {
                    Button("清空历史") {
                        coordinator.clearHistory()
                    }
                    .buttonStyle(VBSecondaryButtonStyle(compact: true))
                }
            }
            .padding(.top, 4)

            TextField("搜索原文或译文…", text: $searchQuery)
                .vbTextField()

            if filteredHistory.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 30))
                        .foregroundColor(VBTheme.textTertiary)
                    Text(coordinator.history.isEmpty ? "暂无翻译记录" : "没有匹配的记录")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(VBTheme.textSecondary)
                    Text("仅保存在本次运行内存中，保护隐私且防止网络异常丢话")
                        .font(.system(size: 11.5))
                        .foregroundColor(VBTheme.textTertiary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(filteredHistory) { item in
                            historyCard(item)
                        }
                    }
                }
            }
        }
        .padding(22)
    }

    private func historyCard(_ item: HistoryItem) -> some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(item.presetShortLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 0.05, green: 0.06, blue: 0.08))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.92), in: Capsule())

                    Text(item.presetName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(VBTheme.textSecondary)

                    if let channel = item.captureChannelLabel {
                        Text(channel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(VBTheme.textTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.05), in: Capsule())
                    }

                    Spacer()

                    if let tMs = item.translationLatencyMs {
                        let cPrefix = item.captureLatencyMs.map { "捕 \($0)ms · " } ?? ""
                        Text("\(cPrefix)译 \(tMs)ms")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(VBTheme.success)
                    }

                    Text(Self.timeFormatter.string(from: item.timestamp))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(VBTheme.textTertiary)
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top) {
                        Text(item.sourceText)
                            .font(.system(size: 12.5))
                            .foregroundColor(VBTheme.textSecondary)
                            .textSelection(.enabled)
                        Spacer()
                        Button("复制原文") {
                            coordinator.copyToClipboard(item.sourceText)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundColor(VBTheme.textTertiary)
                    }

                    Divider().opacity(0.2)

                    if let translated = item.translatedText {
                        HStack(alignment: .top) {
                            Text(translated)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(VBTheme.textPrimary)
                                .textSelection(.enabled)
                            Spacer()
                            Button("复制译文") {
                                coordinator.copyToClipboard(translated)
                            }
                            .buttonStyle(VBPrimaryButtonStyle(compact: true))
                        }
                    } else if let error = item.errorMessage {
                        Text("⚠ 翻译失败：\(error)")
                            .font(.system(size: 12))
                            .foregroundColor(VBTheme.danger)
                    }
                }
            }
        }
    }
}
