import Foundation

public struct PromptPayload: Equatable, Sendable {
    public let systemPrompt: String
    public let userPrompt: String

    public init(systemPrompt: String, userPrompt: String) {
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
    }
}

public enum PromptBuilder {
    public static func build(
        text: String,
        preset: TranslationPreset,
        glossaryTerms: String = ""
    ) -> PromptPayload {
        var rules: [String] = []

        if preset.isBidirectional {
            rules.append(
                "You are a professional bidirectional translator between \(preset.sourceLanguage) and \(preset.targetLanguage)."
            )
            rules.append(
                "Detect the primary language of the user's input: if it is mainly \(preset.sourceLanguage), translate it into \(preset.targetLanguage); if it is mainly \(preset.targetLanguage), translate it into \(preset.sourceLanguage)."
            )
        } else {
            rules.append(
                "You are a professional translator translating user input into \(preset.targetLanguage)."
            )
        }

        let trimmedTone = preset.toneInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTone.isEmpty {
            rules.append("Style and tone requirement: \(trimmedTone)")
        }

        let trimmedGlossary = glossaryTerms.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedGlossary.isEmpty {
            rules.append("Preferred terminology / glossary (follow strictly when applicable):\n\(trimmedGlossary)")
        }

        rules.append(
            "The input may come from speech-to-text. Smooth out obvious spoken disfluencies while strictly preserving the original meaning, names, numbers, technical terms, URLs, and code identifiers."
        )
        rules.append(
            "Output ONLY the final translated text. Do not include explanations, notes, language labels, markdown code fences, or extra surrounding quotation marks."
        )

        return PromptPayload(
            systemPrompt: rules.joined(separator: "\n"),
            userPrompt: text.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
