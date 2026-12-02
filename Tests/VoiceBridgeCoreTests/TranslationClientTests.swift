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
}
