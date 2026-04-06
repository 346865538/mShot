import Foundation
import Security

struct KeychainLLMConfigStore: LLMConfigStore, HotkeySettingsStore {
    struct KeychainClient {
        let copyMatching: (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
        let update: (CFDictionary, CFDictionary) -> OSStatus
        let add: (CFDictionary, UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
        let delete: (CFDictionary) -> OSStatus

        static let live = KeychainClient(
            copyMatching: { query, result in
                SecItemCopyMatching(query, result)
            },
            update: { query, attributes in
                SecItemUpdate(query, attributes)
            },
            add: { query, result in
                SecItemAdd(query, result)
            },
            delete: { query in
                SecItemDelete(query)
            }
        )
    }

    private static let storageLock = NSLock()

    private let service: String
    private let keychainClient: KeychainClient

    private let legacyAPIBaseURLKey = "llm.apiBaseURL"
    private let legacyAPIKeyKey = "llm.apiKey"
    private let legacyModelIDKey = "llm.modelID"

    private let localAPIBaseURLKey = "llm.local.apiBaseURL"
    private let localAPIKeyKey = "llm.local.apiKey"
    private let localModelIDKey = "llm.local.modelID"

    private let cloudAPIBaseURLKey = "llm.cloud.apiBaseURL"
    private let cloudAPIKeyKey = "llm.cloud.apiKey"
    private let cloudModelIDKey = "llm.cloud.modelID"

    private let providerTypeKey = "llm.providerType"
    private let captureHotkeyKey = "shortcut.capture"
    private let ocrHotkeyKey = "shortcut.ocr"
    private let colorPickHotkeyKey = "shortcut.colorPick"

    init(service: String = "com.yz.mShot", keychainClient: KeychainClient = .live) {
        self.service = service
        self.keychainClient = keychainClient
    }

    func loadConfig() throws -> LLMConfig {
        Self.storageLock.lock()
        defer { Self.storageLock.unlock() }

        let providerTypeString = try loadValue(for: providerTypeKey)
        let providerType: TranslationProvider
        if let providerString = providerTypeString,
           let parsed = TranslationProvider(rawValue: providerString) {
            providerType = parsed
        } else {
            // 向后兼容：无 providerType 时默认为云端 LLM
            providerType = .cloudLLM
        }

        let legacySettings = LLMProviderConfig(
            apiBaseURL: try loadValue(for: legacyAPIBaseURLKey) ?? "",
            apiKey: try loadValue(for: legacyAPIKeyKey) ?? "",
            modelID: try loadValue(for: legacyModelIDKey) ?? ""
        )

        let localSettings = try loadProviderSettings(
            apiBaseURLKey: localAPIBaseURLKey,
            apiKeyKey: localAPIKeyKey,
            modelIDKey: localModelIDKey,
            legacyFallback: providerType == .localLLM ? legacySettings : nil
        )

        let cloudSettings = try loadProviderSettings(
            apiBaseURLKey: cloudAPIBaseURLKey,
            apiKeyKey: cloudAPIKeyKey,
            modelIDKey: cloudModelIDKey,
            legacyFallback: providerType == .localLLM ? nil : legacySettings
        )

        return LLMConfig(providerType: providerType, localLLM: localSettings, cloudLLM: cloudSettings)
    }

    func saveConfig(_ config: LLMConfig) throws {
        Self.storageLock.lock()
        defer { Self.storageLock.unlock() }

        let keysToPersist = [
            localAPIBaseURLKey,
            localAPIKeyKey,
            localModelIDKey,
            cloudAPIBaseURLKey,
            cloudAPIKeyKey,
            cloudModelIDKey,
            providerTypeKey,
            legacyAPIBaseURLKey,
            legacyAPIKeyKey,
            legacyModelIDKey
        ]

        var oldValues: [String: String?] = [:]
        for key in keysToPersist {
            oldValues[key] = try loadValue(for: key)
        }

        let activeSettings = config.settings(for: config.providerType)

        do {
            try saveValue(config.localLLM.apiBaseURL, for: localAPIBaseURLKey)
            try saveValue(config.localLLM.apiKey, for: localAPIKeyKey)
            try saveValue(config.localLLM.modelID, for: localModelIDKey)

            try saveValue(config.cloudLLM.apiBaseURL, for: cloudAPIBaseURLKey)
            try saveValue(config.cloudLLM.apiKey, for: cloudAPIKeyKey)
            try saveValue(config.cloudLLM.modelID, for: cloudModelIDKey)

            try saveValue(config.providerType.rawValue, for: providerTypeKey)

            // 向后兼容旧结构：保留一份当前 provider 的镜像值
            try saveValue(activeSettings.apiBaseURL, for: legacyAPIBaseURLKey)
            try saveValue(activeSettings.apiKey, for: legacyAPIKeyKey)
            try saveValue(activeSettings.modelID, for: legacyModelIDKey)
        } catch let saveError {
            if let rollbackError = rollbackIfNeeded(keys: keysToPersist, oldValues: oldValues) {
                throw rollbackError
            }
            throw saveError
        }
    }

    private func loadProviderSettings(
        apiBaseURLKey: String,
        apiKeyKey: String,
        modelIDKey: String,
        legacyFallback: LLMProviderConfig?
    ) throws -> LLMProviderConfig {
        let apiBaseURL = try loadValue(for: apiBaseURLKey) ?? legacyFallback?.apiBaseURL ?? ""
        let apiKey = try loadValue(for: apiKeyKey) ?? legacyFallback?.apiKey ?? ""
        let modelID = try loadValue(for: modelIDKey) ?? legacyFallback?.modelID ?? ""

        return LLMProviderConfig(apiBaseURL: apiBaseURL, apiKey: apiKey, modelID: modelID)
    }

    func loadHotkeySettings() throws -> HotkeySettings {
        Self.storageLock.lock()
        defer { Self.storageLock.unlock() }

        let captureRaw = try loadValue(for: captureHotkeyKey)
        let ocrRaw = try loadValue(for: ocrHotkeyKey)
        let colorPickRaw = try loadValue(for: colorPickHotkeyKey)

        return HotkeySettings(
            capture: captureRaw.flatMap(HotkeyBinding.init(serializedValue:)),
            ocr: ocrRaw.flatMap(HotkeyBinding.init(serializedValue:)),
            colorPick: colorPickRaw.flatMap(HotkeyBinding.init(serializedValue:))
        )
    }

    func saveHotkeySettings(_ settings: HotkeySettings) throws {
        Self.storageLock.lock()
        defer { Self.storageLock.unlock() }

        let oldValues = try [
            captureHotkeyKey: loadValue(for: captureHotkeyKey),
            ocrHotkeyKey: loadValue(for: ocrHotkeyKey),
            colorPickHotkeyKey: loadValue(for: colorPickHotkeyKey)
        ]

        do {
            try restoreValue(settings.capture?.serializedValue, for: captureHotkeyKey)
            try restoreValue(settings.ocr?.serializedValue, for: ocrHotkeyKey)
            try restoreValue(settings.colorPick?.serializedValue, for: colorPickHotkeyKey)
        } catch let saveError {
            if let rollbackError = rollbackIfNeeded(
                keys: [captureHotkeyKey, ocrHotkeyKey, colorPickHotkeyKey],
                oldValues: oldValues
            ) {
                throw rollbackError
            }
            throw saveError
        }
    }

    private func loadValue(for key: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = keychainClient.copyMatching(query as CFDictionary, &result)

        switch status {
        case errSecSuccess:
            guard let data = result as? Data else {
                throw LLMConfigStoreError.keychainStatus(errSecDecode)
            }
            guard let value = String(data: data, encoding: .utf8) else {
                throw LLMConfigStoreError.keychainStatus(errSecDecode)
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw LLMConfigStoreError.keychainStatus(status)
        }
    }

    private func saveValue(_ value: String, for key: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = keychainClient.update(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus != errSecItemNotFound {
            throw LLMConfigStoreError.keychainStatus(updateStatus)
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked

        let addStatus = keychainClient.add(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return
        }

        if addStatus == errSecDuplicateItem {
            let retryUpdateStatus = keychainClient.update(query as CFDictionary, attributes as CFDictionary)
            guard retryUpdateStatus == errSecSuccess else {
                throw LLMConfigStoreError.keychainStatus(retryUpdateStatus)
            }
            return
        }

        throw LLMConfigStoreError.keychainStatus(addStatus)
    }

    private func rollbackIfNeeded(keys: [String], oldValues: [String: String?]) -> LLMConfigStoreError? {
        for key in keys {
            do {
                try restoreValue(oldValues[key] ?? nil, for: key)
            } catch let error as LLMConfigStoreError {
                return error
            } catch {
                return .keychainStatus(errSecInternalComponent)
            }
        }

        return nil
    }

    private func restoreValue(_ value: String?, for key: String) throws {
        if let value {
            try saveValue(value, for: key)
            return
        }

        try deleteValue(for: key)
    }

    private func deleteValue(for key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]

        let status = keychainClient.delete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw LLMConfigStoreError.keychainStatus(status)
        }
    }
}
