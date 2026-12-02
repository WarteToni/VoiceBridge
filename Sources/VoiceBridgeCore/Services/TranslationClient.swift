import Foundation

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await URLSession.shared.data(for: request)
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

public final class TranslationClient: Sendable {
    private let transport: HTTPTransport

    public init(transport: HTTPTransport = URLSessionTransport()) {
        self.transport = transport
    }

    public func translate(
        text: String,
        preset: TranslationPreset,
        config: AppConfig,
        apiKey: String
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
        let request: URLRequest

        switch config.providerKind {
        case .openAICompatible:
            request = try buildOpenAIRequest(prompt: prompt, config: config, apiKey: trimmedKey)
        case .geminiNative:
            request = try buildGeminiRequest(prompt: prompt, config: config, apiKey: trimmedKey)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.send(request)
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

    // MARK: - OpenAI Compatible

    private func buildOpenAIRequest(
        prompt: PromptPayload,
        config: AppConfig,
        apiKey: String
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

        let body = OpenAIChatRequest(
            model: config.modelName.trimmingCharacters(in: .whitespacesAndNewlines),
            temperature: config.temperature,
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
        apiKey: String
    ) throws -> URLRequest {
        let trimmedBase = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let model = config.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString: String
        if trimmedBase.contains(":generateContent") {
            urlString = trimmedBase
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

        let body = GeminiGenerateRequest(
            systemInstruction: .init(role: nil, parts: [.init(text: prompt.systemPrompt)]),
            contents: [.init(role: "user", parts: [.init(text: prompt.userPrompt)])],
            generationConfig: .init(temperature: config.temperature)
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

// MARK: - Wire DTOs

private struct OpenAIChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }
    let model: String
    let temperature: Double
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

private struct GeminiGenerateRequest: Encodable {
    struct Part: Encodable {
        let text: String
    }
    struct Content: Encodable {
        let role: String?
        let parts: [Part]
    }
    struct GenerationConfig: Encodable {
        let temperature: Double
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
