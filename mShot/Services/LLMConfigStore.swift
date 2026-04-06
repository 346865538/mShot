import Foundation
import Security

enum LLMConfigStoreError: Error, Equatable {
    case keychainStatus(OSStatus)
}

struct HotkeySettings: Equatable {
    var capture: HotkeyBinding?
    var ocr: HotkeyBinding?
    var colorPick: HotkeyBinding? = nil
}

protocol LLMConfigStore {
    func loadConfig() throws -> LLMConfig
    func saveConfig(_ config: LLMConfig) throws
}

protocol HotkeySettingsStore {
    func loadHotkeySettings() throws -> HotkeySettings
    func saveHotkeySettings(_ settings: HotkeySettings) throws
}
