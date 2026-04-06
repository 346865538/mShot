//
//  LLMTranslationService.swift
//  mShot
//
//  LLM 翻译服务协议及默认实现
//  调用大语言模型 API 进行文本翻译
//

import Foundation

// MARK: - 服务协议

/// LLM 翻译服务协议
/// 定义使用大语言模型进行文本翻译的能力
protocol LLMTranslationService {

    /// 翻译文本
    ///
    /// - Parameters:
    ///   - text: 要翻译的源文本
    ///   - config: LLM 配置（包含 API 端点、密钥、模型等）
    /// - Returns: 翻译后的文本
    /// - Throws: 翻译过程中的错误
    func translate(text: String, config: LLMConfig) async throws -> String
}

// MARK: - 错误类型

/// LLM 翻译服务错误
/// 封装翻译过程中可能发生的各种错误
struct LLMTranslationServiceError: LocalizedError {

    /// 错误消息
    let message: String

    /// 本地化错误描述
    var errorDescription: String? {
        message
    }
}

// MARK: - 默认实现

/// LLM 翻译服务默认实现
/// 使用 OpenAI 兼容的 Chat Completion API 进行翻译
/// 支持任何兼容 OpenAI API 格式的服务（如 OpenAI、Anthropic、Ollama 等）
struct DefaultLLMTranslationService: LLMTranslationService {

    // MARK: - 请求/响应结构

    /// API 请求载荷
    struct RequestPayload: Encodable {

        /// 消息结构
        struct Message: Encodable {
            let role: String      // 角色：system/user/assistant
            let content: String   // 消息内容
        }

        let model: String         // 模型标识符
        let messages: [Message]   // 消息列表
        let stream: Bool          // 是否流式响应
    }

    /// API 响应载荷
    struct ResponsePayload: Decodable {

        /// 选择结果结构
        struct Choice: Decodable {
            /// 消息结构
            struct Message: Decodable {
                let content: String?  // 回复内容
            }

            let message: Message  // assistant 的回复
        }

        let choices: [Choice]  // 选择列表
    }

    // MARK: - 属性

    /// 网络会话
    /// 用于发送 HTTP 请求
    private let session: URLSession

    // MARK: - 初始化

    /// 初始化翻译服务
    /// - Parameter session: URLSession 实例（默认使用共享实例）
    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - LLMTranslationService 协议实现

    /// 翻译文本
    ///
    /// 实现细节：
    /// 1. 构建 API 端点 URL
    /// 2. 构造 HTTP 请求（包含 API 密钥）
    /// 3. 发送请求并处理响应
    /// 4. 解析并返回翻译结果
    ///
    /// 错误处理：
    /// - HTTP 状态码非 2xx 时抛出错误
    /// - 响应体为空时抛出错误
    /// - 网络错误会包裹后重新抛出
    ///
    /// - Parameters:
    ///   - text: 源文本
    ///   - config: LLM 配置
    /// - Returns: 翻译后的文本
    func translate(text: String, config: LLMConfig) async throws -> String {
        // 步骤1: 构建 API 端点
        let endpointURL = try buildCompletionURL(baseURLString: config.apiBaseURL)

        // 步骤2: 构造 HTTP 请求
        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // 隐藏完整的 API Key，只显示前8位（安全措施）
        let maskedKey = config.apiKey.count > 8
            ? "\(config.apiKey.prefix(8))..."
            : String(config.apiKey.prefix(4)) + (config.apiKey.count > 4 ? "..." : "")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")

        // 步骤3: 构造请求体
        // 使用 System Prompt 指定翻译要求
        let prompt = "请将以下内容翻译为简体中文，只返回翻译结果：\n\(text)"
        let payload = RequestPayload(
            model: config.modelID,
            messages: [
                .init(role: "system", content: "你是翻译助手。"),
                .init(role: "user", content: prompt)
            ],
            stream: false
        )
        let requestBody = try JSONEncoder().encode(payload)
        request.httpBody = requestBody

        // 调试信息（用于错误排查）
        let bodyString = String(data: requestBody, encoding: .utf8) ?? "(无法解析)"
        let debugInfo = """
        [调试信息]
        URL: \(endpointURL.absoluteString)
        Method: \(request.httpMethod ?? "nil")
        Headers: Content-Type=application/json, Authorization=Bearer \(maskedKey)
        Body: \(bodyString)
        """

        // 步骤4: 发送请求并处理响应
        do {
            let (data, response) = try await session.data(for: request)

            // 检查 HTTP 状态码
            if let httpResponse = response as? HTTPURLResponse {
                let statusCode = httpResponse.statusCode
                if !(200 ... 299).contains(statusCode) {
                    let body = String(data: data, encoding: .utf8) ?? "(无法解析响应体)"
                    throw LLMTranslationServiceError(
                        message: "HTTP \(statusCode): \(body)\n\(debugInfo)"
                    )
                }
            }

            // 步骤5: 解析响应
            let decoded = try JSONDecoder().decode(ResponsePayload.self, from: data)
            let content = decoded.choices.first?.message.content?.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines) ?? ""

            // 验证翻译结果
            guard !content.isEmpty else {
                throw LLMTranslationServiceError(message: "empty_translation\n\(debugInfo)")
            }

            return content
        } catch let error as LLMTranslationServiceError {
            throw error
        } catch {
            throw LLMTranslationServiceError(message: "\(error.localizedDescription)\n\(debugInfo)")
        }
    }

    // MARK: - 辅助方法

    /// 构建 Chat Completion API 端点 URL
    /// 自动处理基础 URL 格式，支持不同 API 提供商
    ///
    /// - Parameter baseURLString: 基础 URL 字符串
    /// - Returns: 完整的 API 端点 URL
    private func buildCompletionURL(baseURLString: String) throws -> URL {
        // 验证 URL 有效性
        guard let url = URL(string: baseURLString),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.host != nil else {
            throw LLMTranslationServiceError(message: "invalid_base_url")
        }

        // 确保路径以 /chat/completions 结尾
        let trimmedPath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmedPath.isEmpty {
            components.path = "/chat/completions"
        } else if trimmedPath.hasSuffix("chat/completions") {
            components.path = "/\(trimmedPath)"
        } else {
            components.path = "/\(trimmedPath)/chat/completions"
        }

        guard let endpointURL = components.url else {
            throw LLMTranslationServiceError(message: "invalid_base_url")
        }

        return endpointURL
    }
}