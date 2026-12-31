import Foundation

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse)
}

public protocol StreamingHTTPTransport: HTTPTransport {
    func streamLines(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) async -> Void
    ) async throws -> (statusCode: Int, contentType: String?, errorBody: Data)
}

public struct URLSessionTransport: StreamingHTTPTransport {
    private let session: URLSession

    public init(session: URLSession = URLSessionTransport.makeDefaultSession()) {
        self.session = session
    }

    public static func makeDefaultSession() -> URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.waitsForConnectivity = false
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 35
        return URLSession(configuration: cfg)
    }

    public func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }

    public func streamLines(
        _ request: URLRequest,
        onLine: @escaping @Sendable (String) async -> Void
    ) async throws -> (statusCode: Int, contentType: String?, errorBody: Data) {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.invalidResponse("非 HTTP 响应")
        }

        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        guard (200...299).contains(http.statusCode) else {
            var collected = Data()
            for try await byte in bytes {
                collected.append(byte)
                if collected.count >= 4096 { break }
            }
            return (http.statusCode, contentType, collected)
        }

        for try await line in bytes.lines {
            if Task.isCancelled { break }
            await onLine(line)
        }
        return (http.statusCode, contentType, Data())
    }
}

public enum TranslationError: LocalizedError, Equatable, Sendable {
    case emptyInput
    case missingAPIKey
    case invalidEndpoint(String)
    case httpError(statusCode: Int, detail: String)
    case invalidResponse(String)
    case networkFailure(String)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "没有可翻译的文本"
        case .missingAPIKey:
            return "尚未配置 API Key，请先在设置页填写"
        case .invalidEndpoint(let url):
            return "API 地址格式无效：\(url)"
        case .httpError(let statusCode, let detail):
            if statusCode == 401 || statusCode == 403 {
                return "API Key 无效或无权限（HTTP \(statusCode)）"
            }
            if statusCode == 429 {
                return "请求触发限流，请稍后重试（HTTP 429）"
            }
            return detail.isEmpty ? "接口请求失败（HTTP \(statusCode)）" : "接口报错（HTTP \(statusCode)）：\(detail)"
        case .invalidResponse(let reason):
            return "接口返回解析失败：\(reason)"
        case .networkFailure(let reason):
            return "网络请求失败：\(reason)"
        }
    }
}

public enum SSEDeltaParser {
    /// Extracts incremental text content from an OpenAI-compatible SSE `data: {...}` line.
    public static func extractOpenAIDelta(fromLine line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload != "[DONE]",
              let data = payload.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(OpenAIStreamChunk.self, from: data) else {
            return nil
        }
        return decoded.choices.first?.delta.content
    }

    /// Extracts incremental text content from a Gemini SSE `data: {...}` line.
    public static func extractGeminiDelta(fromLine line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard !payload.isEmpty, payload != "[DONE]",
              let data = payload.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(GeminiGenerateResponse.self, from: data) else {
            return nil
        }
        let text = decoded.candidates?.first?.content?.parts?.compactMap(\.text).joined() ?? ""
        return text.isEmpty ? nil : text
    }
}

public final class TranslationClient: Sendable {
    private let transport: HTTPTransport

    public init(transport: HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    /// Warms up TCP/TLS connection to the configured endpoint while the user is still speaking,
    /// hiding handshake latency behind speech duration.
    public func preconnect(config: AppConfig) {
        let trimmed = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 3.0
        Task {
            _ = try? await transport.send(req)
        }
    }

    public func translate(
        text: String,
        preset: TranslationPreset,
        config: AppConfig,
        apiKey: String
    ) async throws -> String {
        try await translate(
            text: text,
            preset: preset,
            config: config,
            apiKey: apiKey,
            onPartialText: nil
        )
    }

    public func translate(
        text: String,
        preset: TranslationPreset,
        config: AppConfig,
        apiKey: String,
        onPartialText: (@Sendable (String) -> Void)?
    ) async throws -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw TranslationError.emptyInput
        }

        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw TranslationError.missingAPIKey
        }

        let prompt = PromptBuilder.build(
            text: trimmedText,
            preset: preset,
            glossaryTerms: config.glossaryTerms
        )

        let includeThinkingControl = Self.shouldAttachThinkingControl(config: config)

        // Try streaming when requested and supported by transport.
        if config.enableStreamingPreview,
           let onPartialText,
           let streamingTransport = transport as? StreamingHTTPTransport {
            do {
                return try await performStreamingWithFallback(
                    prompt: prompt,
                    config: config,
                    apiKey: trimmedKey,
                    includeThinkingControl: includeThinkingControl,
                    transport: streamingTransport,
                    onPartialText: onPartialText
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch let err as TranslationError {
                // Only fall back to non-streaming if the server didn't return a clear auth/rate error
                switch err {
                case .httpError(let code, _) where code == 401 || code == 403 || code == 429:
                    throw err
                default:
                    break
                }
            } catch {
                // Fall through to standard non-streaming request
            }
        }

        let result = try await performStandardRequestWithFallback(
            prompt: prompt,
            config: config,
            apiKey: trimmedKey,
            includeThinkingControl: includeThinkingControl
        )
        onPartialText?(result)
        return result
    }

    public func testConnection(config: AppConfig, apiKey: String) async throws -> (output: String, latencyMs: Int) {
        let start = Date()
        let output = try await translate(
            text: "你好",
            preset: TranslationPreset.defaults[0],
            config: config,
            apiKey: apiKey
        )
        let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
        return (output, latencyMs)
    }

    // MARK: - Thinking Control Heuristic

    public static func shouldAttachThinkingControl(config: AppConfig) -> Bool {
        guard config.disableModelThinking else { return false }
        let base = config.baseURL.lowercased()
        let model = config.modelName.lowercased()

        switch config.providerKind {
        case .geminiNative:
            return model.contains("2.5") || model.contains("3.") || model.contains("thinking")
        case .openAICompatible:
            return base.contains("bigmodel.cn")
                || base.contains("volces.com")
                || model.contains("glm-4.5")
                || model.contains("glm-4.6")
                || model.contains("glm-4.7")
                || model.contains("glm-5")
                || model.contains("doubao")
        }
    }

    // MARK: - Standard Request + Auto-Fallback + Transient Retry

    private func performStandardRequestWithFallback(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        includeThinkingControl: Bool
    ) async throws -> String {
        do {
            return try await sendStandardOnce(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                includeThinkingControl: includeThinkingControl
            )
        } catch TranslationError.httpError(let statusCode, _)
            where includeThinkingControl && (statusCode == 400 || statusCode == 422) {
            // Endpoint does not recognize thinking parameter -> silently strip & retry
            return try await sendStandardOnce(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                includeThinkingControl: false
            )
        } catch let error as TranslationError where Self.isTransientNetworkError(error) {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { throw CancellationError() }
            return try await sendStandardOnce(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                includeThinkingControl: includeThinkingControl
            )
        }
    }

    private func sendStandardOnce(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        includeThinkingControl: Bool
    ) async throws -> String {
        let request: URLRequest
        switch config.providerKind {
        case .openAICompatible:
            request = try buildOpenAIRequest(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                stream: false,
                disableThinking: includeThinkingControl
            )
        case .geminiNative:
            request = try buildGeminiRequest(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                stream: false,
                disableThinking: includeThinkingControl
            )
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw TranslationError.networkFailure(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw TranslationError.invalidResponse("非 HTTP 响应")
        }

        guard (200...299).contains(http.statusCode) else {
            let detail = extractErrorMessage(from: data)
            throw TranslationError.httpError(statusCode: http.statusCode, detail: detail)
        }

        switch config.providerKind {
        case .openAICompatible:
            return try parseOpenAIResponse(data)
        case .geminiNative:
            return try parseGeminiResponse(data)
        }
    }

    // MARK: - Streaming Request

    private func performStreamingWithFallback(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        includeThinkingControl: Bool,
        transport: StreamingHTTPTransport,
        onPartialText: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        do {
            return try await sendStreamOnce(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                includeThinkingControl: includeThinkingControl,
                transport: transport,
                onPartialText: onPartialText
            )
        } catch TranslationError.httpError(let statusCode, _)
            where includeThinkingControl && (statusCode == 400 || statusCode == 422) {
            return try await sendStreamOnce(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                includeThinkingControl: false,
                transport: transport,
                onPartialText: onPartialText
            )
        }
    }

    private func sendStreamOnce(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        includeThinkingControl: Bool,
        transport: StreamingHTTPTransport,
        onPartialText: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let request: URLRequest
        switch config.providerKind {
        case .openAICompatible:
            request = try buildOpenAIRequest(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                stream: true,
                disableThinking: includeThinkingControl
            )
        case .geminiNative:
            request = try buildGeminiRequest(
                prompt: prompt,
                config: config,
                apiKey: apiKey,
                stream: true,
                disableThinking: includeThinkingControl
            )
        }

        let collector = StreamAccumulator()
        let provider = config.providerKind
        let result = try await transport.streamLines(request) { line in
            let delta: String?
            switch provider {
            case .openAICompatible:
                delta = SSEDeltaParser.extractOpenAIDelta(fromLine: line)
            case .geminiNative:
                delta = SSEDeltaParser.extractGeminiDelta(fromLine: line)
            }
            if let delta, !delta.isEmpty {
                let snapshot = await collector.append(delta)
                onPartialText(snapshot)
            }
        }

        guard (200...299).contains(result.statusCode) else {
            let detail = extractErrorMessage(from: result.errorBody)
            throw TranslationError.httpError(statusCode: result.statusCode, detail: detail)
        }

        let finalText = await collector.value().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !finalText.isEmpty else {
            throw TranslationError.invalidResponse("流式响应未返回译文")
        }
        return finalText
    }

    private static func isTransientNetworkError(_ error: TranslationError) -> Bool {
        if case .networkFailure(let reason) = error {
            let lower = reason.lowercased()
            return lower.contains("-1001")
                || lower.contains("-1004")
                || lower.contains("-1005")
                || lower.contains("-1009")
                || lower.contains("timed out")
                || lower.contains("timeout")
                || lower.contains("connection")
                || lower.contains("lost")
                || lower.contains("超时")
                || lower.contains("连接")
        }
        return false
    }

    // MARK: - OpenAI Compatible

    private func buildOpenAIRequest(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        stream: Bool,
        disableThinking: Bool
    ) throws -> URLRequest {
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let urlString = trimmedBase.hasSuffix("/chat/completions")
            ? trimmedBase
            : "\(trimmedBase)/chat/completions"

        guard let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true else {
            throw TranslationError.invalidEndpoint(config.baseURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = config.requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if stream {
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        }

        let body = OpenAIChatRequest(
            model: config.modelName.trimmingCharacters(in: .whitespacesAndNewlines),
            temperature: config.temperature,
            stream: stream ? true : nil,
            thinking: disableThinking ? .init(type: "disabled") : nil,
            messages: [
                .init(role: "system", content: prompt.systemPrompt),
                .init(role: "user", content: prompt.userPrompt)
            ]
        )
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func parseOpenAIResponse(_ data: Data) throws -> String {
        let decoded: OpenAIChatResponse
        do {
            decoded = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        } catch {
            throw TranslationError.invalidResponse("无法解析 OpenAI 响应 JSON")
        }

        guard let content = decoded.choices.first?.message.content?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !content.isEmpty else {
            throw TranslationError.invalidResponse("返回译文为空")
        }
        return content
    }

    // MARK: - Gemini Native

    private func buildGeminiRequest(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String,
        stream: Bool,
        disableThinking: Bool
    ) throws -> URLRequest {
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let model = config.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString: String
        if trimmedBase.contains(":generateContent") || trimmedBase.contains(":streamGenerateContent") {
            urlString = trimmedBase
        } else if stream {
            urlString = "\(trimmedBase)/v1beta/models/\(model):streamGenerateContent?alt=sse"
        } else {
            urlString = "\(trimmedBase)/v1beta/models/\(model):generateContent"
        }

        guard let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true else {
            throw TranslationError.invalidEndpoint(config.baseURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = config.requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let genConfig = GeminiGenerateRequest.GenerationConfig(
            temperature: config.temperature,
            thinkingConfig: disableThinking ? .init(thinkingBudget: 0) : nil
        )
        let body = GeminiGenerateRequest(
            systemInstruction: .init(role: nil, parts: [.init(text: prompt.systemPrompt)]),
            contents: [.init(role: "user", parts: [.init(text: prompt.userPrompt)])],
            generationConfig: genConfig
        )
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func parseGeminiResponse(_ data: Data) throws -> String {
        let decoded: GeminiGenerateResponse
        do {
            decoded = try JSONDecoder().decode(GeminiGenerateResponse.self, from: data)
        } catch {
            throw TranslationError.invalidResponse("无法解析 Gemini 响应 JSON")
        }

        let joined = decoded.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !joined.isEmpty else {
            throw TranslationError.invalidResponse("Gemini 返回译文为空")
        }
        return joined
    }

    private func extractErrorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = json["error"] as? [String: Any],
           let msg = err["message"] as? String {
            return String(msg.prefix(140))
        }
        if let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty {
            return String(raw.prefix(140))
        }
        return ""
    }
}

private actor StreamAccumulator {
    private var buffer = ""

    func append(_ delta: String) -> String {
        buffer.append(delta)
        return buffer
    }

    func value() -> String {
        buffer
    }
}

// MARK: - Wire DTOs

private struct OpenAIChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }
    struct Thinking: Encodable {
        let type: String
    }
    let model: String
    let temperature: Double
    let stream: Bool?
    let thinking: Thinking?
    let messages: [Message]
}

private struct OpenAIChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}

private struct OpenAIStreamChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
        }
        let delta: Delta
    }
    let choices: [Choice]
}

private struct GeminiGenerateRequest: Encodable {
    struct Part: Encodable {
        let text: String
    }
    struct Content: Encodable {
        let role: String?
        let parts: [Part]
    }
    struct ThinkingConfig: Encodable {
        let thinkingBudget: Int
    }
    struct GenerationConfig: Encodable {
        let temperature: Double
        let thinkingConfig: ThinkingConfig?
    }
    enum CodingKeys: String, CodingKey {
        case systemInstruction = "system_instruction"
        case contents
        case generationConfig
    }
    let systemInstruction: Content
    let contents: [Content]
    let generationConfig: GenerationConfig
}

private struct GeminiGenerateResponse: Decodable {
    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable {
                let text: String?
            }
            let parts: [Part]?
        }
        let content: Content?
    }
    let candidates: [Candidate]?
}
