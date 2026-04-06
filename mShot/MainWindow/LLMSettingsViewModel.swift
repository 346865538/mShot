import Foundation
import Combine

@MainActor
final class LLMSettingsViewModel: ObservableObject {
    @Published var providerType: TranslationProvider = .cloudLLM {
        didSet {
            handleProviderChange(from: oldValue, to: providerType)
        }
    }
    @Published var apiBaseURL: String = ""
    @Published var apiKey: String = ""
    @Published var modelID: String = ""
    @Published var statusMessage: String?

    private let store: LLMConfigStore
    private let validator = LLMConfigValidator()

    private var draftConfig: LLMConfig = .empty
    private var isApplyingViewState = false

    init(store: LLMConfigStore) {
        self.store = store
    }

    nonisolated deinit {}

    func load() {
        do {
            let config = try store.loadConfig()
            draftConfig = config
            applyEditorFields(for: config.providerType)
            statusMessage = nil
        } catch {
            draftConfig = .empty
            applyEditorFields(for: .cloudLLM)
            statusMessage = "读取配置失败"
        }
    }

    @discardableResult
    func save() -> Bool {
        persistEditorFields(for: providerType)

        var normalizedConfig = draftConfig
        normalizedConfig.providerType = providerType
        normalizedConfig.localLLM = normalized(settings: normalizedConfig.localLLM)
        normalizedConfig.cloudLLM = normalized(settings: normalizedConfig.cloudLLM)

        if let validationError = validator.validate(normalizedConfig) {
            statusMessage = validationError.message
            return false
        }

        do {
            try store.saveConfig(normalizedConfig)
            draftConfig = normalizedConfig
            applyEditorFields(for: providerType)
            statusMessage = "保存成功"
            return true
        } catch {
            statusMessage = "保存失败"
            return false
        }
    }

    private func handleProviderChange(from oldProvider: TranslationProvider, to newProvider: TranslationProvider) {
        guard !isApplyingViewState, oldProvider != newProvider else {
            return
        }

        persistEditorFields(for: oldProvider)
        applyEditorTextFields(for: newProvider)
    }

    private func persistEditorFields(for provider: TranslationProvider) {
        var settings = draftConfig.settings(for: provider)
        settings.apiBaseURL = apiBaseURL
        settings.apiKey = apiKey
        settings.modelID = modelID
        draftConfig.update(settings: settings, for: provider)
    }

    private func applyEditorFields(for provider: TranslationProvider) {
        isApplyingViewState = true
        providerType = provider
        applyEditorTextFields(for: provider)
        isApplyingViewState = false
    }

    private func applyEditorTextFields(for provider: TranslationProvider) {
        let settings = draftConfig.settings(for: provider)
        apiBaseURL = settings.apiBaseURL
        apiKey = settings.apiKey
        modelID = settings.modelID
    }

    private func normalized(settings: LLMProviderConfig) -> LLMProviderConfig {
        LLMProviderConfig(
            apiBaseURL: settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            modelID: settings.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
