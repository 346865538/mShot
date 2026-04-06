import XCTest
import Security
@testable import mShot

private final class InMemoryLLMConfigStore: LLMConfigStore {
    var stored: LLMConfig = .empty
    var loadError: Error?
    var saveError: Error?

    func loadConfig() throws -> LLMConfig {
        if let loadError {
            throw loadError
        }
        return stored
    }

    func saveConfig(_ config: LLMConfig) throws {
        if let saveError {
            throw saveError
        }
        stored = config
    }

    nonisolated deinit {}
}

final class LLMSettingsViewModelTests: XCTestCase {
    @MainActor
    func test_loadCopiesStoredCloudValuesToFields() {
        let store = InMemoryLLMConfigStore()
        store.stored = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-model"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.example.com", apiKey: "key", modelID: "model")
        )
        let viewModel = LLMSettingsViewModel(store: store)

        viewModel.load()

        XCTAssertEqual(viewModel.providerType, .cloudLLM)
        XCTAssertEqual(viewModel.apiBaseURL, "https://api.example.com")
        XCTAssertEqual(viewModel.apiKey, "key")
        XCTAssertEqual(viewModel.modelID, "model")
        XCTAssertNil(viewModel.statusMessage)
    }

    @MainActor
    func test_loadCopiesStoredLocalValuesToFields() {
        let store = InMemoryLLMConfigStore()
        store.stored = LLMConfig(
            providerType: .localLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-model"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.example.com", apiKey: "cloud-key", modelID: "cloud-model")
        )
        let viewModel = LLMSettingsViewModel(store: store)

        viewModel.load()

        XCTAssertEqual(viewModel.providerType, .localLLM)
        XCTAssertEqual(viewModel.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(viewModel.apiKey, "")
        XCTAssertEqual(viewModel.modelID, "local-model")
        XCTAssertNil(viewModel.statusMessage)
    }

    @MainActor
    func test_providerSwitchKeepsDraftForBothProviders() {
        let store = InMemoryLLMConfigStore()
        let viewModel = LLMSettingsViewModel(store: store)

        viewModel.providerType = .cloudLLM
        viewModel.apiBaseURL = "https://cloud.example.com/v1"
        viewModel.apiKey = "cloud-key"
        viewModel.modelID = "cloud-model"

        viewModel.providerType = .localLLM
        viewModel.apiBaseURL = "http://localhost:11434/v1"
        viewModel.apiKey = ""
        viewModel.modelID = "local-model"

        viewModel.providerType = .cloudLLM
        XCTAssertEqual(viewModel.apiBaseURL, "https://cloud.example.com/v1")
        XCTAssertEqual(viewModel.apiKey, "cloud-key")
        XCTAssertEqual(viewModel.modelID, "cloud-model")

        viewModel.providerType = .localLLM
        XCTAssertEqual(viewModel.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(viewModel.apiKey, "")
        XCTAssertEqual(viewModel.modelID, "local-model")
    }

    @MainActor
    func test_loadShowsErrorMessageWhenStoreThrows() {
        let store = InMemoryLLMConfigStore()
        store.loadError = LLMConfigStoreError.keychainStatus(errSecAuthFailed)
        let viewModel = LLMSettingsViewModel(store: store)

        viewModel.load()

        XCTAssertEqual(viewModel.statusMessage, "读取配置失败")
        XCTAssertEqual(viewModel.providerType, .cloudLLM) // 默认值
    }

    @MainActor
    func test_loadClearsFieldsWhenStoreThrows() {
        let store = InMemoryLLMConfigStore()
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.providerType = .localLLM
        viewModel.apiBaseURL = "https://old.example.com"
        viewModel.apiKey = "old-key"
        viewModel.modelID = "old-model"
        store.loadError = LLMConfigStoreError.keychainStatus(errSecAuthFailed)

        viewModel.load()

        XCTAssertEqual(viewModel.providerType, .cloudLLM) // 默认值
        XCTAssertEqual(viewModel.apiBaseURL, "")
        XCTAssertEqual(viewModel.apiKey, "")
        XCTAssertEqual(viewModel.modelID, "")
        XCTAssertEqual(viewModel.statusMessage, "读取配置失败")
    }

    @MainActor
    func test_saveShowsValidationMessageWhenInvalid() {
        let store = InMemoryLLMConfigStore()
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.providerType = .cloudLLM
        viewModel.apiBaseURL = "invalid"
        viewModel.apiKey = "k"
        viewModel.modelID = "m"

        let isSaved = viewModel.save()

        XCTAssertFalse(isSaved)
        XCTAssertEqual(viewModel.statusMessage, "API 地址格式不正确")
    }

    @MainActor
    func test_saveShowsFailureMessageWhenStoreThrows() {
        let store = InMemoryLLMConfigStore()
        store.saveError = LLMConfigStoreError.keychainStatus(errSecAuthFailed)
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.providerType = .cloudLLM
        viewModel.apiBaseURL = "https://api.example.com"
        viewModel.apiKey = "k"
        viewModel.modelID = "m"

        let isSaved = viewModel.save()

        XCTAssertFalse(isSaved)
        XCTAssertEqual(viewModel.statusMessage, "保存失败")
    }

    @MainActor
    func test_saveTrimsValuesBeforePersisting() throws {
        let store = InMemoryLLMConfigStore()
        store.stored = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-keep"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://old.example.com", apiKey: "old", modelID: "old")
        )
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.load()
        viewModel.providerType = .cloudLLM
        viewModel.apiBaseURL = " https://api.example.com "
        viewModel.apiKey = " k "
        viewModel.modelID = " m "

        let isSaved = viewModel.save()

        XCTAssertTrue(isSaved)
        let saved = try store.loadConfig()
        XCTAssertEqual(saved.providerType, .cloudLLM)
        XCTAssertEqual(saved.cloudLLM.apiBaseURL, "https://api.example.com")
        XCTAssertEqual(saved.cloudLLM.apiKey, "k")
        XCTAssertEqual(saved.cloudLLM.modelID, "m")
        XCTAssertEqual(saved.localLLM.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(saved.localLLM.modelID, "local-keep")
        XCTAssertEqual(viewModel.apiBaseURL, "https://api.example.com")
        XCTAssertEqual(viewModel.apiKey, "k")
        XCTAssertEqual(viewModel.modelID, "m")
    }

    @MainActor
    func test_savePersistsAndShowsSuccessMessage() throws {
        let store = InMemoryLLMConfigStore()
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.providerType = .localLLM
        viewModel.apiBaseURL = "http://localhost:11434/v1"
        viewModel.apiKey = ""
        viewModel.modelID = "m"

        let isSaved = viewModel.save()

        XCTAssertTrue(isSaved)
        XCTAssertEqual(viewModel.statusMessage, "保存成功")
        let loaded = try store.loadConfig()
        XCTAssertEqual(loaded.providerType, .localLLM)
        XCTAssertEqual(loaded.localLLM.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(loaded.localLLM.apiKey, "")
        XCTAssertEqual(loaded.localLLM.modelID, "m")
    }

    @MainActor
    func test_saveWithGoogleTranslateSkipsValidationAndKeepsExistingProviderConfigs() throws {
        let store = InMemoryLLMConfigStore()
        store.stored = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-model"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.example.com", apiKey: "cloud-key", modelID: "cloud-model")
        )
        let viewModel = LLMSettingsViewModel(store: store)
        viewModel.load()
        viewModel.providerType = .googleTranslate
        viewModel.apiBaseURL = ""
        viewModel.apiKey = ""
        viewModel.modelID = ""

        let isSaved = viewModel.save()

        XCTAssertTrue(isSaved)
        XCTAssertEqual(viewModel.statusMessage, "保存成功")

        let loaded = try store.loadConfig()
        XCTAssertEqual(loaded.providerType, .googleTranslate)
        XCTAssertEqual(loaded.localLLM.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(loaded.localLLM.modelID, "local-model")
        XCTAssertEqual(loaded.cloudLLM.apiBaseURL, "https://api.example.com")
        XCTAssertEqual(loaded.cloudLLM.apiKey, "cloud-key")
        XCTAssertEqual(loaded.cloudLLM.modelID, "cloud-model")
    }
}
