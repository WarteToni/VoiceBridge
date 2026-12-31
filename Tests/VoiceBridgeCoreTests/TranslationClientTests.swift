import XCTest
@testable import VoiceBridgeCore

private final class MockTransport: HTTPTransport, @unchecked Sendable {
    var lastRequest: URLRequest?
    var handler: (URLRequest) throws -> (Data, URLResponse)

    init(handler: @escaping (URLRequest) throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        return try handler(request)
    }
}

final class TranslationClientTests: XCTestCase {
    func testOpenAICompatibleRequestAndResponseParsing() async throws {
        let transport = MockTransport { request in
            let responseJSON = """
            {"choices":[{"message":{"role":"assistant","content":"  Good morning, could we meet at 3 PM?  "}}]}
            """
            let http = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(responseJSON.utf8), http)
        }

        let client = TranslationClient(transport: transport)
        var config = AppConfig()
        config.providerKind = .openAICompatible
        config.baseURL = "https://api.deepseek.com/v1/"
        config.modelName = "deepseek-chat"

        let translated = try await client.translate(
            text: "早上好，我们下午三点能开会吗？",
            preset: TranslationPreset.defaults[0],
            config: config,
            apiKey: "sk-test-123"
        )

        XCTAssertEqual(translated, "Good morning, could we meet at 3 PM?")
        XCTAssertEqual(transport.lastRequest?.url?.absoluteString, "https://api.deepseek.com/v1/chat/completions")
        XCTAssertEqual(transport.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test-123")
    }

    func testGeminiNativeRequestAndResponseParsing() async throws {
        let transport = MockTransport { request in
            let responseJSON = """
            {"candidates":[{"content":{"parts":[{"text":"Guten Tag, "},{"text":"wie geht es Ihnen?"}]}}]}
            """
            let http = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(responseJSON.utf8), http)
        }

        let client = TranslationClient(transport: transport)
        var config = AppConfig()
        config.providerKind = .geminiNative
        config.baseURL = "https://generativelanguage.googleapis.com"
        config.modelName = "gemini-2.5-flash"

        let translated = try await client.translate(
            text: "您好，您最近怎么样？",
            preset: TranslationPreset.defaults[3],
            config: config,
            apiKey: "gm-test-key"
        )

        XCTAssertEqual(translated, "Guten Tag, wie geht es Ihnen?")
        XCTAssertEqual(
            transport.lastRequest?.url?.absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
        )
        XCTAssertEqual(transport.lastRequest?.value(forHTTPHeaderField: "x-goog-api-key"), "gm-test-key")
    }

    func testMissingAPIKeyThrowsError() async {
        let transport = MockTransport { _ in
            XCTFail("Transport should not be called when API key is missing")
            throw URLError(.cancelled)
        }
        let client = TranslationClient(transport: transport)
        do {
            _ = try await client.translate(
                text: "测试",
                preset: TranslationPreset.defaults[0],
                config: AppConfig(),
                apiKey: "   "
            )
            XCTFail("Expected missingAPIKey error")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .missingAPIKey)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testHTTPErrorExtractsErrorDetail() async {
        let transport = MockTransport { request in
            let body = #"{"error":{"message":"Invalid API key provided"}}"#
            let http = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), http)
        }
        let client = TranslationClient(transport: transport)
        do {
            _ = try await client.translate(
                text: "测试",
                preset: TranslationPreset.defaults[0],
                config: AppConfig(),
                apiKey: "bad-key"
            )
            XCTFail("Expected httpError")
        } catch let error as TranslationError {
            XCTAssertEqual(error, .httpError(statusCode: 401, detail: "Invalid API key provided"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testZhipuGLMAttachesDisabledThinkingAndFallsBackOnHTTP400() async throws {
        var capturedBodies: [String] = []
        let transport = MockTransport { request in
            let bodyStr = request.httpBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            capturedBodies.append(bodyStr)
            if capturedBodies.count == 1 {
                let err = #"{"error":{"message":"Unknown field thinking"}}"#
                let http = HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!
                return (Data(err.utf8), http)
            }
            let ok = #"{"choices":[{"message":{"role":"assistant","content":"Fast fallback works!"}}]}"#
            let http = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(ok.utf8), http)
        }

        let client = TranslationClient(transport: transport)
        var config = AppConfig()
        config.providerKind = .openAICompatible
        config.baseURL = "https://open.bigmodel.cn/api/coding/paas/v4"
        config.modelName = "glm-5.3-flash"
        config.disableModelThinking = true

        let output = try await client.translate(
            text: "测试一下极速回退",
            preset: TranslationPreset.defaults[0],
            config: config,
            apiKey: "sk-zhipu"
        )

        XCTAssertEqual(output, "Fast fallback works!")
        XCTAssertEqual(capturedBodies.count, 2)
        XCTAssertTrue(capturedBodies[0].contains("\"thinking\""))
        XCTAssertTrue(capturedBodies[0].contains("\"disabled\""))
        XCTAssertFalse(capturedBodies[1].contains("\"thinking\""))
    }

    func testGeminiAttachesZeroThinkingBudget() async throws {
        var bodyStr = ""
        let transport = MockTransport { request in
            bodyStr = request.httpBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let ok = #"{"candidates":[{"content":{"parts":[{"text":"Hello!"}]}}]}"#
            let http = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(ok.utf8), http)
        }

        let client = TranslationClient(transport: transport)
        var config = AppConfig()
        config.providerKind = .geminiNative
        config.baseURL = "https://generativelanguage.googleapis.com"
        config.modelName = "gemini-2.5-flash"
        config.disableModelThinking = true

        let output = try await client.translate(
            text: "你好",
            preset: TranslationPreset.defaults[0],
            config: config,
            apiKey: "gm-key"
        )

        XCTAssertEqual(output, "Hello!")
        XCTAssertTrue(bodyStr.contains("\"thinkingBudget\":0"))
    }

    func testSSEDeltaParsersExtractChunksCleanly() {
        let openAILine = #"data: {"choices":[{"delta":{"content":"Hello "}}]}"#
        XCTAssertEqual(SSEDeltaParser.extractOpenAIDelta(fromLine: openAILine), "Hello ")
        XCTAssertNil(SSEDeltaParser.extractOpenAIDelta(fromLine: "data: [DONE]"))

        let geminiLine = #"data: {"candidates":[{"content":{"parts":[{"text":"world!"}]}}]}"#
        XCTAssertEqual(SSEDeltaParser.extractGeminiDelta(fromLine: geminiLine), "world!")
    }

    func testTransientTimeoutRetriesOnceAndSucceeds() async throws {
        var attempts = 0
        let transport = MockTransport { request in
            attempts += 1
            if attempts == 1 {
                throw URLError(.timedOut)
            }
            let ok = #"{"choices":[{"message":{"role":"assistant","content":"Recovered!"}}]}"#
            let http = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(ok.utf8), http)
        }

        let client = TranslationClient(transport: transport)
        let output = try await client.translate(
            text: "重连测试",
            preset: TranslationPreset.defaults[0],
            config: AppConfig(),
            apiKey: "sk-test"
        )

        XCTAssertEqual(output, "Recovered!")
        XCTAssertEqual(attempts, 2)
    }
}
