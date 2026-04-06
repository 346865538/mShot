import XCTest
@testable import mShot

final class HotkeyBindingTests: XCTestCase {
    func test_serializedValueUsesKeyCodeAndModifiers() {
        let binding = HotkeyBinding(keyCode: 49, modifiers: 786_432)

        XCTAssertEqual(binding.serializedValue, "49:786432")
    }

    func test_initFromSerializedValueParsesBinding() {
        let binding = HotkeyBinding(serializedValue: "36:131072")

        XCTAssertEqual(binding, HotkeyBinding(keyCode: 36, modifiers: 131_072))
    }

    func test_initFromSerializedValueReturnsNilForInvalidValue() {
        XCTAssertNil(HotkeyBinding(serializedValue: ""))
        XCTAssertNil(HotkeyBinding(serializedValue: "20"))
        XCTAssertNil(HotkeyBinding(serializedValue: "a:b"))
        XCTAssertNil(HotkeyBinding(serializedValue: "20::3"))
    }
}
