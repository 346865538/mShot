import Foundation
import Security
import XCTest
@testable import mShot

@MainActor
final class KeychainLLMConfigStoreTests: XCTestCase {
    private let keychainKeys = [
        "llm.apiBaseURL", "llm.apiKey", "llm.modelID", "llm.providerType",
        "llm.local.apiBaseURL", "llm.local.apiKey", "llm.local.modelID",
        "llm.cloud.apiBaseURL", "llm.cloud.apiKey", "llm.cloud.modelID",
        "shortcut.capture", "shortcut.ocr", "shortcut.colorPick"
    ]

    func test_loadConfigReturnsEmptyWhenNoItemsStored() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        let config = try store.loadConfig()

        XCTAssertEqual(config.providerType, .cloudLLM) // 向后兼容默认值
        XCTAssertEqual(config.apiBaseURL, "")
        XCTAssertEqual(config.apiKey, "")
        XCTAssertEqual(config.modelID, "")
    }

    func test_saveConfigThenLoadConfigReturnsStoredValues() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)
        let expected = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "test-key", modelID: "gpt-4o-mini")

        try store.saveConfig(expected)
        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded, expected)
    }

    func test_saveConfigPersistsLocalAndCloudIndependently() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        let expected = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "deepseek-r1:1.5b"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.example.com/v1", apiKey: "test-key", modelID: "gpt-4o-mini")
        )

        try store.saveConfig(expected)
        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded, expected)
    }

    func test_saveConfigTwiceOverwritesExistingValues() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        let first = LLMConfig(
            providerType: .localLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-first"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.first.example.com", apiKey: "cloud-first", modelID: "cloud-first")
        )
        let second = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11435/v1", apiKey: "", modelID: "local-second"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.second.example.com", apiKey: "cloud-second", modelID: "cloud-second")
        )

        try store.saveConfig(first)
        try store.saveConfig(second)
        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded, second)
    }

    func test_loadConfigFallsBackToLegacyValuesForCloudProvider() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        try injectKeychainValue(TranslationProvider.cloudLLM.rawValue, service: service, account: "llm.providerType")
        try injectKeychainValue("https://legacy.example.com/v1", service: service, account: "llm.apiBaseURL")
        try injectKeychainValue("legacy-key", service: service, account: "llm.apiKey")
        try injectKeychainValue("legacy-model", service: service, account: "llm.modelID")

        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded.providerType, .cloudLLM)
        XCTAssertEqual(loaded.cloudLLM.apiBaseURL, "https://legacy.example.com/v1")
        XCTAssertEqual(loaded.cloudLLM.apiKey, "legacy-key")
        XCTAssertEqual(loaded.cloudLLM.modelID, "legacy-model")
        XCTAssertEqual(loaded.localLLM, .empty)
    }

    func test_loadConfigFallsBackToLegacyValuesForLocalProvider() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        try injectKeychainValue(TranslationProvider.localLLM.rawValue, service: service, account: "llm.providerType")
        try injectKeychainValue("http://localhost:11434/v1", service: service, account: "llm.apiBaseURL")
        try injectKeychainValue("", service: service, account: "llm.apiKey")
        try injectKeychainValue("legacy-local-model", service: service, account: "llm.modelID")

        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded.providerType, .localLLM)
        XCTAssertEqual(loaded.localLLM.apiBaseURL, "http://localhost:11434/v1")
        XCTAssertEqual(loaded.localLLM.apiKey, "")
        XCTAssertEqual(loaded.localLLM.modelID, "legacy-local-model")
        XCTAssertEqual(loaded.cloudLLM, .empty)
    }

    func test_loadConfigPrefersBucketedValuesOverLegacyValues() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        try injectKeychainValue(TranslationProvider.cloudLLM.rawValue, service: service, account: "llm.providerType")
        try injectKeychainValue("https://legacy.example.com/v1", service: service, account: "llm.apiBaseURL")
        try injectKeychainValue("legacy-key", service: service, account: "llm.apiKey")
        try injectKeychainValue("legacy-model", service: service, account: "llm.modelID")

        try injectKeychainValue("https://bucket.example.com/v1", service: service, account: "llm.cloud.apiBaseURL")
        try injectKeychainValue("bucket-key", service: service, account: "llm.cloud.apiKey")
        try injectKeychainValue("bucket-model", service: service, account: "llm.cloud.modelID")

        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded.providerType, .cloudLLM)
        XCTAssertEqual(loaded.cloudLLM.apiBaseURL, "https://bucket.example.com/v1")
        XCTAssertEqual(loaded.cloudLLM.apiKey, "bucket-key")
        XCTAssertEqual(loaded.cloudLLM.modelID, "bucket-model")
    }

    func test_saveConfigRollsBackToEmptyWhenAddFailsMidway() throws {
        let keychain = MockKeychainClient()
        keychain.failingAddAccounts = ["llm.local.apiKey"]

        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())
        let newConfig = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "new-key", modelID: "new-model")

        XCTAssertThrowsError(try store.saveConfig(newConfig)) { error in
            XCTAssertEqual(error as? LLMConfigStoreError, .keychainStatus(errSecAuthFailed))
        }

        let loaded = try store.loadConfig()
        XCTAssertEqual(loaded.providerType, .cloudLLM) // 向后兼容默认值
        XCTAssertEqual(loaded.apiBaseURL, "")
        XCTAssertEqual(loaded.apiKey, "")
        XCTAssertEqual(loaded.modelID, "")
    }

    func test_saveConfigThrowsWhenRollbackFails() throws {
        let keychain = MockKeychainClient()
        keychain.failingAddAccounts = ["llm.local.apiKey"]
        keychain.failingDeleteAccounts = ["llm.local.apiBaseURL"]

        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())
        let newConfig = LLMConfig(providerType: .localLLM, apiBaseURL: "https://new.example.com", apiKey: "new-key", modelID: "new-model")

        XCTAssertThrowsError(try store.saveConfig(newConfig)) { error in
            XCTAssertEqual(error as? LLMConfigStoreError, .keychainStatus(errSecAuthFailed))
        }

        let loaded = try store.loadConfig()
        XCTAssertEqual(loaded.providerType, .cloudLLM)
        XCTAssertEqual(loaded.localLLM.apiBaseURL, "https://new.example.com")
        XCTAssertEqual(loaded.localLLM.apiKey, "")
        XCTAssertEqual(loaded.localLLM.modelID, "")
        XCTAssertEqual(loaded.cloudLLM, .empty)
    }

    func test_saveAndLoadHotkeys() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        let expected = HotkeySettings(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_310_720),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648)
        )

        try store.saveHotkeySettings(expected)
        let loaded = try store.loadHotkeySettings()

        XCTAssertEqual(loaded, expected)
    }

    func test_saveAndLoadHotkeysWithEmptyValues() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        try store.saveHotkeySettings(.init(capture: nil, ocr: nil, colorPick: nil))
        let loaded = try store.loadHotkeySettings()

        XCTAssertNil(loaded.capture)
        XCTAssertNil(loaded.ocr)
        XCTAssertNil(loaded.colorPick)
    }

    func test_loadHotkeysIgnoresInvalidStoredValue() throws {
        let service = uniqueService()
        defer { deleteAllItems(service: service) }
        let store = KeychainLLMConfigStore(service: service)

        try injectKeychainValue("invalid", service: service, account: "shortcut.capture")
        let loaded = try store.loadHotkeySettings()

        XCTAssertNil(loaded.capture)
        XCTAssertNil(loaded.ocr)
        XCTAssertNil(loaded.colorPick)
    }

    func test_saveHotkeySettingsRollsBackToPreviousValuesWhenSaveFailsMidway() throws {
        let keychain = MockKeychainClient()
        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())

        let oldSettings = HotkeySettings(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_310_720),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648)
        )
        try store.saveHotkeySettings(oldSettings)

        keychain.failingUpdateAccounts = ["shortcut.colorPick"]
        let newSettings = HotkeySettings(
            capture: HotkeyBinding(keyCode: 21, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 32, modifiers: 1_310_720),
            colorPick: HotkeyBinding(keyCode: 36, modifiers: 1_179_648)
        )

        XCTAssertThrowsError(try store.saveHotkeySettings(newSettings)) { error in
            XCTAssertEqual(error as? LLMConfigStoreError, .keychainStatus(errSecAuthFailed))
        }

        let loaded = try store.loadHotkeySettings()
        XCTAssertEqual(loaded, oldSettings)
    }

    func test_saveHotkeySettingsThrowsWhenRollbackFailsAndKeepsPartiallyUpdatedValues() throws {
        let keychain = MockKeychainClient()
        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())

        let oldSettings = HotkeySettings(
            capture: HotkeyBinding(keyCode: 20, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 31, modifiers: 1_310_720),
            colorPick: HotkeyBinding(keyCode: 35, modifiers: 1_179_648)
        )
        try store.saveHotkeySettings(oldSettings)

        keychain.failingUpdateAccounts = ["shortcut.colorPick"]
        keychain.updateStatusSequenceByAccount["shortcut.capture"] = [errSecSuccess, errSecAuthFailed]

        let newSettings = HotkeySettings(
            capture: HotkeyBinding(keyCode: 21, modifiers: 1_179_648),
            ocr: HotkeyBinding(keyCode: 32, modifiers: 1_310_720),
            colorPick: HotkeyBinding(keyCode: 36, modifiers: 1_179_648)
        )

        XCTAssertThrowsError(try store.saveHotkeySettings(newSettings)) { error in
            XCTAssertEqual(error as? LLMConfigStoreError, .keychainStatus(errSecAuthFailed))
        }

        let loaded = try store.loadHotkeySettings()
        XCTAssertEqual(loaded.capture, newSettings.capture)
        XCTAssertEqual(loaded.ocr, newSettings.ocr)
        XCTAssertEqual(loaded.colorPick, oldSettings.colorPick)
    }

    func test_saveConfigRetriesUpdateWhenAddReturnsDuplicateItem() throws {
        let keychain = MockKeychainClient()
        keychain.duplicateOnAddOnlyWhenExistingAccounts = ["llm.local.apiBaseURL"]

        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())
        let first = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-first"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://first.example.com", apiKey: "first-key", modelID: "first-model")
        )
        let second = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11435/v1", apiKey: "", modelID: "local-second"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://second.example.com", apiKey: "second-key", modelID: "second-model")
        )

        try store.saveConfig(first)
        try store.saveConfig(second)
        let loaded = try store.loadConfig()

        XCTAssertEqual(loaded, second)
    }

    func test_saveConfigThrowsWhenDuplicateRetryUpdateFails() throws {
        let keychain = MockKeychainClient()
        keychain.duplicateOnAddAccounts = ["llm.local.apiBaseURL"]
        keychain.updateStatusSequenceByAccount["llm.local.apiBaseURL"] = [errSecItemNotFound, errSecAuthFailed]

        let store = KeychainLLMConfigStore(service: uniqueService(), keychainClient: keychain.makeClient())
        let config = LLMConfig(
            providerType: .cloudLLM,
            localLLM: LLMProviderConfig(apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "local-model"),
            cloudLLM: LLMProviderConfig(apiBaseURL: "https://api.example.com/v1", apiKey: "test-key", modelID: "gpt-4o-mini")
        )

        XCTAssertThrowsError(try store.saveConfig(config)) { error in
            XCTAssertEqual(error as? LLMConfigStoreError, .keychainStatus(errSecAuthFailed))
        }
    }

    private func uniqueService() -> String {
        "com.yz.mShot.tests.\(UUID().uuidString)"
    }

    private func injectKeychainValue(_ value: String, service: String, account: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus != errSecItemNotFound {
            throw LLMConfigStoreError.keychainStatus(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw LLMConfigStoreError.keychainStatus(addStatus)
        }
    }

    private func deleteAllItems(service: String) {
        for key in keychainKeys {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: key
            ]
            SecItemDelete(query as CFDictionary)
        }
    }
}

private final class MockKeychainClient {
    var storage: [String: Data] = [:]
    var failingAddAccounts: Set<String> = []
    var failingUpdateAccounts: Set<String> = []
    var failingDeleteAccounts: Set<String> = []
    var duplicateOnAddAccounts: Set<String> = []
    var duplicateOnAddOnlyWhenExistingAccounts: Set<String> = []
    var updateStatusSequenceByAccount: [String: [OSStatus]] = [:]
    var failureStatus: OSStatus = errSecAuthFailed

    func makeClient() -> KeychainLLMConfigStore.KeychainClient {
        KeychainLLMConfigStore.KeychainClient(
            copyMatching: { query, result in
                guard let account = Self.account(from: query) else {
                    return errSecParam
                }

                guard let data = self.storage[account] else {
                    return errSecItemNotFound
                }

                result?.pointee = data as CFData
                return errSecSuccess
            },
            update: { query, attributes in
                guard let account = Self.account(from: query) else {
                    return errSecParam
                }

                if var queuedStatuses = self.updateStatusSequenceByAccount[account], !queuedStatuses.isEmpty {
                    let nextStatus = queuedStatuses.removeFirst()
                    self.updateStatusSequenceByAccount[account] = queuedStatuses
                    if nextStatus != errSecSuccess {
                        return nextStatus
                    }
                }

                if self.failingUpdateAccounts.contains(account) {
                    return self.failureStatus
                }

                guard self.storage[account] != nil else {
                    return errSecItemNotFound
                }

                guard let valueData = Self.valueData(from: attributes) else {
                    return errSecParam
                }

                self.storage[account] = valueData
                return errSecSuccess
            },
            add: { query, _ in
                guard let account = Self.account(from: query) else {
                    return errSecParam
                }

                if self.failingAddAccounts.contains(account) {
                    return self.failureStatus
                }

                if self.duplicateOnAddAccounts.contains(account) {
                    return errSecDuplicateItem
                }

                if self.duplicateOnAddOnlyWhenExistingAccounts.contains(account), self.storage[account] != nil {
                    return errSecDuplicateItem
                }

                guard let valueData = Self.valueData(from: query) else {
                    return errSecParam
                }

                guard self.storage[account] == nil else {
                    return errSecDuplicateItem
                }

                self.storage[account] = valueData
                return errSecSuccess
            },
            delete: { query in
                guard let account = Self.account(from: query) else {
                    return errSecParam
                }

                if self.failingDeleteAccounts.contains(account) {
                    return self.failureStatus
                }

                if self.storage.removeValue(forKey: account) == nil {
                    return errSecItemNotFound
                }

                return errSecSuccess
            }
        )
    }

    private static func account(from query: CFDictionary) -> String? {
        let dictionary = query as NSDictionary
        return dictionary[kSecAttrAccount as String] as? String
    }

    private static func valueData(from query: CFDictionary) -> Data? {
        let dictionary = query as NSDictionary
        return dictionary[kSecValueData as String] as? Data
    }

    nonisolated deinit {}
}
