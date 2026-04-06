import Foundation

enum LLMConfigValidationError: Equatable {
    case invalidAPIBaseURL
    case emptyAPIKey
    case emptyModelID
    case invalidProvider

    var message: String {
        switch self {
        case .invalidAPIBaseURL:
            return "API 地址格式不正确"
        case .emptyAPIKey:
            return "请填写 API Key"
        case .emptyModelID:
            return "请填写模型 ID"
        case .invalidProvider:
            return "翻译源类型无效"
        }
    }
}

struct LLMConfigValidator {
    func validate(_ config: LLMConfig) -> LLMConfigValidationError? {
        let baseURL = config.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelID = config.modelID.trimmingCharacters(in: .whitespacesAndNewlines)

        // 谷歌翻译无需验证
        guard config.providerType != .googleTranslate else {
            return nil
        }

        // 验证 URL
        guard let url = URL(string: baseURL),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host != nil else {
            return .invalidAPIBaseURL
        }

        // 云端 LLM 需要 API Key
        if config.providerType == .cloudLLM {
            guard !apiKey.isEmpty else {
                return .emptyAPIKey
            }
        }

        // 本地和云端都需要 Model ID
        guard !modelID.isEmpty else {
            return .emptyModelID
        }

        return nil
    }
}
