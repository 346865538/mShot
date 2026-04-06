import XCTest
@testable import mShot

final class LLMConfigValidatorTests: XCTestCase {
    func test_validateRejectsInvalidURL() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "not-a-url", apiKey: "k", modelID: "m")

        let error = validator.validate(config)

        XCTAssertEqual(error, .invalidAPIBaseURL)
    }

    func test_validateRejectsNonHTTPSchemeURL() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "ftp://api.example.com", apiKey: "k", modelID: "m")

        let error = validator.validate(config)

        XCTAssertEqual(error, .invalidAPIBaseURL)
    }

    func test_validateAcceptsValidURLWithSurroundingSpaces() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: " https://api.example.com/v1 ", apiKey: "k", modelID: "m")

        let error = validator.validate(config)

        XCTAssertNil(error)
    }

    func test_validateRejectsEmptyAPIKeyForCloudLLM() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com", apiKey: " ", modelID: "m")

        let error = validator.validate(config)

        XCTAssertEqual(error, .emptyAPIKey)
    }

    func test_validateAcceptsEmptyAPIKeyForLocalLLM() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .localLLM, apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "m")

        let error = validator.validate(config)

        XCTAssertNil(error)
    }

    func test_validateRejectsEmptyModelID() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com", apiKey: "k", modelID: "")

        let error = validator.validate(config)

        XCTAssertEqual(error, .emptyModelID)
    }

    func test_validatePrioritizesURLBeforeOtherFields() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "invalid", apiKey: "", modelID: "")

        let error = validator.validate(config)

        XCTAssertEqual(error, .invalidAPIBaseURL)
    }

    func test_validateAcceptsValidCloudConfig() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .cloudLLM, apiBaseURL: "https://api.example.com/v1", apiKey: "k", modelID: "gpt-4o")

        let error = validator.validate(config)

        XCTAssertNil(error)
    }

    func test_validateAcceptsValidLocalConfig() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .localLLM, apiBaseURL: "http://localhost:11434/v1", apiKey: "", modelID: "deepseek-r1:1.5b")

        let error = validator.validate(config)

        XCTAssertNil(error)
    }

    func test_validateSkipsAllForGoogleTranslate() {
        let validator = LLMConfigValidator()
        let config = LLMConfig(providerType: .googleTranslate, apiBaseURL: "", apiKey: "", modelID: "")

        let error = validator.validate(config)

        XCTAssertNil(error)
    }
}
