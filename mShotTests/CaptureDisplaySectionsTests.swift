import XCTest
@testable import mShot

final class CaptureDisplaySectionsTests: XCTestCase {
    func test_composeReturnsExpectedOrder() {
        let sections = CaptureDisplaySections.compose(
            hasDownloadsAccess: false,
            userMessage: "保存成功",
            ocrText: "hello",
            translationText: "你好",
            colorText: "#AABBCC"
        )

        XCTAssertEqual(sections.map(\.kind), [.warning, .message, .ocr, .translation, .color])
    }

    func test_composeReturnsPlaceholderWhenAllEmpty() {
        let sections = CaptureDisplaySections.compose(
            hasDownloadsAccess: true,
            userMessage: nil,
            ocrText: nil,
            translationText: nil,
            colorText: nil
        )

        XCTAssertEqual(sections.count, 1)
        XCTAssertEqual(sections.first?.kind, .placeholder)
        XCTAssertEqual(sections.first?.body, "暂无内容")
    }

    func test_colorSectionIsMarkedAsEmphasized() {
        let sections = CaptureDisplaySections.compose(
            hasDownloadsAccess: true,
            userMessage: nil,
            ocrText: nil,
            translationText: nil,
            colorText: "#112233"
        )

        XCTAssertEqual(sections.first?.kind, .color)
        XCTAssertEqual(sections.first?.emphasis, .high)
    }
}
