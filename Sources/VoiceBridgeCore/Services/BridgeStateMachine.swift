import Foundation

public enum BridgeState: Equatable, Sendable {
    case idle
    case listening(sessionId: UUID, autoTriggerDoubao: Bool, draftText: String)
    case capturing(sessionId: UUID, draftText: String)
    case translating(sessionId: UUID, sourceText: String)
    case pasting(sessionId: UUID, translatedText: String)
    case error(message: String, sourceText: String?)

    public var isActiveSession: Bool {
        switch self {
        case .idle: return false
        default: return true
        }
    }
}

public enum BridgeEvent: Equatable, Sendable {
    case startVoiceSession(sessionId: UUID = UUID(), autoTriggerDoubao: Bool)
    case voiceKeyReleased
    case hudTextChanged(String)
    case captureDebounceFired(sessionId: UUID)
    case captureTimeoutFired(sessionId: UUID)
    case translationSucceeded(sessionId: UUID, translatedText: String)
    case translationFailed(sessionId: UUID, message: String)
    case pasteCompleted(sessionId: UUID)
    case cancelRequested
    case dismissError
}

public enum BridgeEffect: Equatable, Sendable {
    case showHUDAndCaptureFocus
    case triggerDoubaoStart
    case triggerDoubaoStop
    case scheduleCaptureDebounce(sessionId: UUID)
    case scheduleCaptureTimeout(sessionId: UUID)
    case cancelTimers
    case requestTranslation(sessionId: UUID, text: String)
    case hideHUDAndPaste(sessionId: UUID, text: String)
    case hideHUDAndRestoreFocus
    case recordHistory(sourceText: String, translatedText: String?, errorMessage: String?)
    case updateHUD
}

public struct BridgeStateMachine: Sendable {
    public private(set) var state: BridgeState = .idle

    public init() {}

    @discardableResult
    public mutating func handle(_ event: BridgeEvent) -> [BridgeEffect] {
        switch (state, event) {
        case (.idle, .startVoiceSession(let sessionId, let autoTrigger)),
             (.error, .startVoiceSession(let sessionId, let autoTrigger)):
            state = .listening(sessionId: sessionId, autoTriggerDoubao: autoTrigger, draftText: "")
            var effects: [BridgeEffect] = [.cancelTimers, .showHUDAndCaptureFocus]
            if autoTrigger {
                effects.append(.triggerDoubaoStart)
            }
            effects.append(.updateHUD)
            return effects

        case (.listening(let sessionId, let autoTrigger, _), .hudTextChanged(let text)):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if autoTrigger {
                state = .listening(sessionId: sessionId, autoTriggerDoubao: true, draftText: text)
                return [.updateHUD]
            } else {
                guard !trimmed.isEmpty else {
                    state = .listening(sessionId: sessionId, autoTriggerDoubao: false, draftText: "")
                    return [.updateHUD]
                }
                state = .capturing(sessionId: sessionId, draftText: text)
                return [
                    .scheduleCaptureDebounce(sessionId: sessionId),
                    .updateHUD
                ]
            }

        case (.listening(let sessionId, let autoTrigger, let draftText), .voiceKeyReleased):
            guard autoTrigger else { return [] }
            state = .capturing(sessionId: sessionId, draftText: draftText)
            var effects: [BridgeEffect] = [
                .triggerDoubaoStop,
                .scheduleCaptureTimeout(sessionId: sessionId),
                .updateHUD
            ]
            if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                effects.append(.scheduleCaptureDebounce(sessionId: sessionId))
            }
            return effects

        case (.capturing(let sessionId, _), .hudTextChanged(let text)):
            state = .capturing(sessionId: sessionId, draftText: text)
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return [.updateHUD] }
            return [
                .scheduleCaptureDebounce(sessionId: sessionId),
                .updateHUD
            ]

        case (.capturing(let activeId, let draftText), .captureDebounceFired(let firedId)):
            guard activeId == firedId else { return [] }
            let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return [] }
            state = .translating(sessionId: activeId, sourceText: trimmed)
            return [
                .cancelTimers,
                .requestTranslation(sessionId: activeId, text: trimmed),
                .updateHUD
            ]

        case (.capturing(let activeId, let draftText), .captureTimeoutFired(let firedId)):
            guard activeId == firedId else { return [] }
            let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                state = .translating(sessionId: activeId, sourceText: trimmed)
                return [
                    .cancelTimers,
                    .requestTranslation(sessionId: activeId, text: trimmed),
                    .updateHUD
                ]
            }
            state = .idle
            return [.cancelTimers, .hideHUDAndRestoreFocus, .updateHUD]

        case (.translating(let activeId, let sourceText), .translationSucceeded(let firedId, let translated)):
            guard activeId == firedId else { return [] }
            state = .pasting(sessionId: activeId, translatedText: translated)
            return [
                .recordHistory(sourceText: sourceText, translatedText: translated, errorMessage: nil),
                .hideHUDAndPaste(sessionId: activeId, text: translated),
                .updateHUD
            ]

        case (.translating(let activeId, let sourceText), .translationFailed(let firedId, let message)):
            guard activeId == firedId else { return [] }
            state = .error(message: message, sourceText: sourceText)
            return [
                .recordHistory(sourceText: sourceText, translatedText: nil, errorMessage: message),
                .updateHUD
            ]

        case (.pasting(let activeId, _), .pasteCompleted(let firedId)):
            guard activeId == firedId else { return [] }
            state = .idle
            return [.updateHUD]

        case (.listening(_, let autoTrigger, _), .cancelRequested):
            state = .idle
            var effects: [BridgeEffect] = [.cancelTimers]
            if autoTrigger {
                effects.append(.triggerDoubaoStop)
            }
            effects.append(.hideHUDAndRestoreFocus)
            effects.append(.updateHUD)
            return effects

        case (.capturing, .cancelRequested),
             (.translating, .cancelRequested),
             (.error, .cancelRequested),
             (.error, .dismissError):
            state = .idle
            return [.cancelTimers, .hideHUDAndRestoreFocus, .updateHUD]

        default:
            return []
        }
    }
}
