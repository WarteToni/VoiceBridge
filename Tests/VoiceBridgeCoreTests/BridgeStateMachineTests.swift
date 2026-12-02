import XCTest
@testable import VoiceBridgeCore

final class BridgeStateMachineTests: XCTestCase {
    func testAutoTriggerHappyPath() {
        var sm = BridgeStateMachine()
        let sid = UUID()

        let startEffects = sm.handle(.startVoiceSession(sessionId: sid, autoTriggerDoubao: true))
        XCTAssertEqual(sm.state, .listening(sessionId: sid, autoTriggerDoubao: true, draftText: ""))
        XCTAssertEqual(startEffects, [.cancelTimers, .showHUDAndCaptureFocus, .triggerDoubaoStart, .updateHUD])

        let releaseEffects = sm.handle(.voiceKeyReleased)
        XCTAssertEqual(sm.state, .capturing(sessionId: sid, draftText: ""))
        XCTAssertEqual(releaseEffects, [.triggerDoubaoStop, .scheduleCaptureTimeout(sessionId: sid), .updateHUD])

        let textEffects = sm.handle(.hudTextChanged("明天发邮件确认方案"))
        XCTAssertEqual(sm.state, .capturing(sessionId: sid, draftText: "明天发邮件确认方案"))
        XCTAssertEqual(textEffects, [.scheduleCaptureDebounce(sessionId: sid), .updateHUD])

        let debounceEffects = sm.handle(.captureDebounceFired(sessionId: sid))
        XCTAssertEqual(sm.state, .translating(sessionId: sid, sourceText: "明天发邮件确认方案"))
        XCTAssertEqual(debounceEffects, [.cancelTimers, .requestTranslation(sessionId: sid, text: "明天发邮件确认方案"), .updateHUD])

        let translatedEffects = sm.handle(.translationSucceeded(sessionId: sid, translatedText: "I'll email tomorrow to confirm the plan."))
        XCTAssertEqual(sm.state, .pasting(sessionId: sid, translatedText: "I'll email tomorrow to confirm the plan."))
        XCTAssertEqual(translatedEffects, [
            .recordHistory(sourceText: "明天发邮件确认方案", translatedText: "I'll email tomorrow to confirm the plan.", errorMessage: nil),
            .hideHUDAndPaste(sessionId: sid, text: "I'll email tomorrow to confirm the plan."),
            .updateHUD
        ])

        let doneEffects = sm.handle(.pasteCompleted(sessionId: sid))
        XCTAssertEqual(sm.state, .idle)
        XCTAssertEqual(doneEffects, [.updateHUD])
    }

    func testManualInHUDModeCapturesDirectlyOnTextArrival() {
        var sm = BridgeStateMachine()
        let sid = UUID()

        let startEffects = sm.handle(.startVoiceSession(sessionId: sid, autoTriggerDoubao: false))
        XCTAssertFalse(startEffects.contains(.triggerDoubaoStart))
        XCTAssertEqual(sm.state, .listening(sessionId: sid, autoTriggerDoubao: false, draftText: ""))

        let textEffects = sm.handle(.hudTextChanged("我想约明天下午开会"))
        XCTAssertEqual(sm.state, .capturing(sessionId: sid, draftText: "我想约明天下午开会"))
        XCTAssertEqual(textEffects, [.scheduleCaptureDebounce(sessionId: sid), .updateHUD])
    }

    func testCancelDuringTranslationIgnoresStaleResponse() {
        var sm = BridgeStateMachine()
        let sid = UUID()

        sm.handle(.startVoiceSession(sessionId: sid, autoTriggerDoubao: true))
        sm.handle(.voiceKeyReleased)
        sm.handle(.hudTextChanged("测试取消"))
        sm.handle(.captureDebounceFired(sessionId: sid))

        let cancelEffects = sm.handle(.cancelRequested)
        XCTAssertEqual(sm.state, .idle)
        XCTAssertEqual(cancelEffects, [.cancelTimers, .hideHUDAndRestoreFocus, .updateHUD])

        let staleEffects = sm.handle(.translationSucceeded(sessionId: sid, translatedText: "Test cancel"))
        XCTAssertEqual(sm.state, .idle)
        XCTAssertTrue(staleEffects.isEmpty)
    }

    func testEmptyCaptureTimeoutReturnsToIdleCleanly() {
        var sm = BridgeStateMachine()
        let sid = UUID()

        sm.handle(.startVoiceSession(sessionId: sid, autoTriggerDoubao: true))
        sm.handle(.voiceKeyReleased)
        let timeoutEffects = sm.handle(.captureTimeoutFired(sessionId: sid))

        XCTAssertEqual(sm.state, .idle)
        XCTAssertEqual(timeoutEffects, [.cancelTimers, .hideHUDAndRestoreFocus, .updateHUD])
    }

    func testTranslationFailurePreservesSourceTextInHistoryAndErrorState() {
        var sm = BridgeStateMachine()
        let sid = UUID()

        sm.handle(.startVoiceSession(sessionId: sid, autoTriggerDoubao: true))
        sm.handle(.voiceKeyReleased)
        sm.handle(.hudTextChanged("请帮我发一封德语邮件"))
        sm.handle(.captureDebounceFired(sessionId: sid))

        let failEffects = sm.handle(.translationFailed(sessionId: sid, message: "网络超时"))
        XCTAssertEqual(sm.state, .error(message: "网络超时", sourceText: "请帮我发一封德语邮件"))
        XCTAssertEqual(failEffects, [
            .recordHistory(sourceText: "请帮我发一封德语邮件", translatedText: nil, errorMessage: "网络超时"),
            .updateHUD
        ])
    }
}
