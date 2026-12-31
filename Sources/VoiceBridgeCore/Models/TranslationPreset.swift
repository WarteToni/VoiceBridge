import Foundation

public struct TranslationPreset: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var shortLabel: String
    public var sourceLanguage: String
    public var targetLanguage: String
    public var isBidirectional: Bool
    public var toneInstruction: String

    public init(
        id: UUID = UUID(),
        name: String,
        shortLabel: String,
        sourceLanguage: String,
        targetLanguage: String,
        isBidirectional: Bool = true,
        toneInstruction: String = ""
    ) {
        self.id = id
        self.name = name
        self.shortLabel = shortLabel
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.isBidirectional = isBidirectional
        self.toneInstruction = toneInstruction
    }

    public static let cnEnNaturalId = UUID(uuidString: "11111111-1111-1111-1111-111111111101")!
    public static let cnEnBusinessId = UUID(uuidString: "11111111-1111-1111-1111-111111111102")!
    public static let cnDeCasualId = UUID(uuidString: "11111111-1111-1111-1111-111111111103")!
    public static let cnDeFormalId = UUID(uuidString: "11111111-1111-1111-1111-111111111104")!

    public static let defaults: [TranslationPreset] = [
        TranslationPreset(
            id: cnEnNaturalId,
            name: "中 ↔ 英（自然）",
            shortLabel: "EN",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "English",
            isBidirectional: true,
            toneInstruction: "Use natural, idiomatic, clear everyday phrasing suitable for chat and daily work."
        ),
        TranslationPreset(
            id: cnEnBusinessId,
            name: "中 ↔ 英（商务邮件）",
            shortLabel: "EN·Mail",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "English",
            isBidirectional: true,
            toneInstruction: "When translating into English, use polished, polite, concise professional business email style."
        ),
        TranslationPreset(
            id: cnDeCasualId,
            name: "中 ↔ 德（日常 du）",
            shortLabel: "DE",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "German",
            isBidirectional: true,
            toneInstruction: "When translating into German, use natural conversational German with informal 'du' form unless context clearly requires otherwise."
        ),
        TranslationPreset(
            id: cnDeFormalId,
            name: "中 ↔ 德（正式 Sie）",
            shortLabel: "DE·Sie",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "German",
            isBidirectional: true,
            toneInstruction: "When translating into German, use formal, polite business/email German with formal 'Sie' form and proper capitalization."
        )
    ]

    public static let quickAddTemplates: [TranslationPreset] = [
        TranslationPreset(
            name: "中 ↔ 日（礼貌敬语）",
            shortLabel: "JP",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "Japanese",
            isBidirectional: true,
            toneInstruction: "Use polite, natural Japanese (desu/masu form) suitable for business and daily communication."
        ),
        TranslationPreset(
            name: "中 ↔ 法（自然）",
            shortLabel: "FR",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "French",
            isBidirectional: true,
            toneInstruction: "Use clear, idiomatic French. Use 'vous' for formal/business context."
        ),
        TranslationPreset(
            name: "中 ↔ 韩（礼貌）",
            shortLabel: "KR",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "Korean",
            isBidirectional: true,
            toneInstruction: "Use polite Korean (haeyoche/hapsyoche as appropriate)."
        ),
        TranslationPreset(
            name: "中 ↔ 西（自然）",
            shortLabel: "ES",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "Spanish",
            isBidirectional: true,
            toneInstruction: "Use natural neutral international Spanish."
        ),
        TranslationPreset(
            name: "英 ↔ 德（商务）",
            shortLabel: "EN·DE",
            sourceLanguage: "English",
            targetLanguage: "German",
            isBidirectional: true,
            toneInstruction: "Professional business phrasing; use formal 'Sie' when translating into German."
        ),
        TranslationPreset(
            name: "中 ↔ 繁（港台）",
            shortLabel: "ZH·TW",
            sourceLanguage: "Simplified Chinese",
            targetLanguage: "Traditional Chinese",
            isBidirectional: true,
            toneInstruction: "Use natural Traditional Chinese terminology and punctuation."
        )
    ]
}
