//
//  LLMConfig.swift
//  mShot
//
//  LLM 翻译服务配置模型
//  定义翻译服务提供商的配置信息，包括 API 端点、密钥、模型等
//

import Foundation

// MARK: - 翻译服务提供商类型

/// 翻译服务提供商枚举
/// 支持多种翻译后端：
/// - 本地 LLM：自部署的大语言模型
/// - 云端 LLM：OpenAI、Anthropic 等云服务
/// - 谷歌翻译：传统机器翻译 API
enum TranslationProvider: String, Codable, CaseIterable {

    /// 本地部署的 LLM 服务
    /// 适合有私有化部署需求的用户
    case localLLM = "本地 LLM"

    /// 云端 LLM 服务
    /// 使用 OpenAI、Anthropic 等第三方 API
    case cloudLLM = "云端 LLM"

    /// 谷歌翻译 API
    /// 传统机器翻译，适合简单场景
    case googleTranslate = "谷歌翻译"
}

// MARK: - LLM 提供商配置

/// 单个 LLM 提供商的配置结构体
/// 包含连接特定 API 服务所需的全部参数
struct LLMProviderConfig: Equatable {

    /// API 基础 URL
    /// 例如：https://api.openai.com/v1
    var apiBaseURL: String

    /// API 密钥
    /// 用于身份验证的密文
    var apiKey: String

    /// 模型标识符
    /// 例如：gpt-4o、claude-3-opus
    var modelID: String

    /// 空配置常量
    /// 用于未配置或重置场景
    static let empty = LLMProviderConfig(apiBaseURL: "", apiKey: "", modelID: "")
}

// MARK: - LLM 完整配置

/// LLM 翻译服务完整配置
/// 管理所有提供商配置，支持运行时切换
struct LLMConfig: Equatable {

    // MARK: - 属性

    /// 当前选中的翻译服务提供商
    var providerType: TranslationProvider

    /// 本地 LLM 配置
    /// 当 providerType 为 .localLLM 时使用
    var localLLM: LLMProviderConfig

    /// 云端 LLM 配置
    /// 当 providerType 为 .cloudLLM 时使用
    var cloudLLM: LLMProviderConfig

    // MARK: - 初始化

    /// 完整初始化器
    /// - Parameters:
    ///   - providerType: 服务提供商类型
    ///   - localLLM: 本地 LLM 配置
    ///   - cloudLLM: 云端 LLM 配置
    init(
        providerType: TranslationProvider,
        localLLM: LLMProviderConfig,
        cloudLLM: LLMProviderConfig
    ) {
        self.providerType = providerType
        self.localLLM = localLLM
        self.cloudLLM = cloudLLM
    }

    /// 便捷初始化器
    /// 根据提供商类型自动分配配置到对应字段
    /// - Parameters:
    ///   - providerType: 服务提供商类型
    ///   - apiBaseURL: API 基础 URL
    ///   - apiKey: API 密钥
    ///   - modelID: 模型标识符
    init(
        providerType: TranslationProvider,
        apiBaseURL: String,
        apiKey: String,
        modelID: String
    ) {
        self.providerType = providerType
        let activeConfig = LLMProviderConfig(apiBaseURL: apiBaseURL, apiKey: apiKey, modelID: modelID)

        switch providerType {
        case .localLLM:
            self.localLLM = activeConfig
            self.cloudLLM = .empty
        case .cloudLLM:
            self.localLLM = .empty
            self.cloudLLM = activeConfig
        case .googleTranslate:
            self.localLLM = .empty
            self.cloudLLM = .empty
        }
    }

    /// 空配置常量
    static let empty = LLMConfig(providerType: .cloudLLM, localLLM: .empty, cloudLLM: .empty)

    // MARK: - 计算属性

    /// 当前提供商的 API 基础 URL
    /// 根据 providerType 自动返回对应配置
    var apiBaseURL: String {
        get { settings(for: providerType).apiBaseURL }
        set {
            var settings = settings(for: providerType)
            settings.apiBaseURL = newValue
            update(settings: settings, for: providerType)
        }
    }

    /// 当前提供商的 API 密钥
    var apiKey: String {
        get { settings(for: providerType).apiKey }
        set {
            var settings = settings(for: providerType)
            settings.apiKey = newValue
            update(settings: settings, for: providerType)
        }
    }

    /// 当前提供商的模型标识符
    var modelID: String {
        get { settings(for: providerType).modelID }
        set {
            var settings = settings(for: providerType)
            settings.modelID = newValue
            update(settings: settings, for: providerType)
        }
    }

    // MARK: - 方法

    /// 获取指定提供商的配置
    /// - Parameter provider: 翻译服务提供商
    /// - Returns: 对应的配置对象
    func settings(for provider: TranslationProvider) -> LLMProviderConfig {
        switch provider {
        case .localLLM:
            return localLLM
        case .cloudLLM:
            return cloudLLM
        case .googleTranslate:
            return .empty
        }
    }

    /// 更新指定提供商的配置
    /// - Parameters:
    ///   - settings: 新的配置对象
    ///   - provider: 目标提供商
    mutating func update(settings: LLMProviderConfig, for provider: TranslationProvider) {
        switch provider {
        case .localLLM:
            localLLM = settings
        case .cloudLLM:
            cloudLLM = settings
        case .googleTranslate:
            // 谷歌翻译不需要配置
            return
        }
    }
}