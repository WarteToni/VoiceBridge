import Foundation

public struct HistoryItem: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let presetName: String
    public let presetShortLabel: String
    public let sourceText: String
    public let translatedText: String?
    public let errorMessage: String?
    public let captureLatencyMs: Int?
    public let translationLatencyMs: Int?
    public let captureChannelLabel: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        presetName: String,
        presetShortLabel: String,
        sourceText: String,
        translatedText: String? = nil,
        errorMessage: String? = nil,
        captureLatencyMs: Int? = nil,
        translationLatencyMs: Int? = nil,
        captureChannelLabel: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.presetName = presetName
        self.presetShortLabel = presetShortLabel
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.errorMessage = errorMessage
        self.captureLatencyMs = captureLatencyMs
        self.translationLatencyMs = translationLatencyMs
        self.captureChannelLabel = captureChannelLabel
    }
}

public struct HistoryStore: Sendable {
    public static let defaultMaxItems = 10
    public private(set) var items: [HistoryItem] = []
    private let maxItems: Int

    public init(maxItems: Int = HistoryStore.defaultMaxItems) {
        self.maxItems = max(1, maxItems)
    }

    public mutating func record(_ item: HistoryItem) {
        items.insert(item, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
    }

    public mutating func clear() {
        items.removeAll()
    }
}
