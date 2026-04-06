import XCTest
@testable import mShot

final class MainWindowVisualStyleTests: XCTestCase {
func test_statusToneReturnsSuccessForSuccessMessage() {
XCTAssertEqual(StatusMessageStyleResolver.tone(for: "保存成功"), .success)
XCTAssertEqual(StatusMessageStyleResolver.tone(for: "取色成功: #AABBCC（已复制）"), .success)
}

func test_statusToneReturnsErrorForFailureMessage() {
XCTAssertEqual(StatusMessageStyleResolver.tone(for: "保存失败"), .error)
XCTAssertEqual(StatusMessageStyleResolver.tone(for: "无法进入截图模式，请重试"), .error)
}

func test_statusToneReturnsInfoForNeutralMessage() {
XCTAssertEqual(StatusMessageStyleResolver.tone(for: "OCR识别中"), .info)
}

func test_statusToneReturnsNilForEmptyMessage() {
XCTAssertNil(StatusMessageStyleResolver.tone(for: nil))
XCTAssertNil(StatusMessageStyleResolver.tone(for: " "))
}

func test_visualTokenRadiiAndSpacingMatchSpecRange() {
XCTAssertEqual(MainWindowVisualStyle.cardCornerRadius, 12)
XCTAssertEqual(MainWindowVisualStyle.controlCornerRadius, 9)
XCTAssertEqual(MainWindowVisualStyle.pagePadding, 24)
XCTAssertEqual(MainWindowVisualStyle.sectionSpacing, 12)
}

func test_darkThemeColorsAreDefined() {
XCTAssertNotNil(MainWindowVisualStyle.windowBackground)
XCTAssertNotNil(MainWindowVisualStyle.cardBackground)
XCTAssertNotNil(MainWindowVisualStyle.cardBorder)
XCTAssertNotNil(MainWindowVisualStyle.accentAmber)
XCTAssertNotNil(MainWindowVisualStyle.textPrimary)
XCTAssertNotNil(MainWindowVisualStyle.textSecondary)
}

func test_statusColorsAdaptedForDarkBackground() {
let successBg = MainWindowVisualStyle.statusBackground(for: .success)
let errorBg = MainWindowVisualStyle.statusBackground(for: .error)
let infoBg = MainWindowVisualStyle.statusBackground(for: .info)
XCTAssertNotNil(successBg)
XCTAssertNotNil(errorBg)
XCTAssertNotNil(infoBg)
}
}