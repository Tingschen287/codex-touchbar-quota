import XCTest
@testable import CodexQuotaBar

final class QuotaModelsTests: XCTestCase {
    func testRemainingPercentIsClamped() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 25, resetLabel: "14:20").remainingPercent, 75)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: -10, resetLabel: "14:20").remainingPercent, 100)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 150, resetLabel: "14:20").remainingPercent, 0)
    }

    func testColorStateUsesUsedPercent() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 49.9, resetLabel: "14:20").colorState, .green)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 50, resetLabel: "14:20").colorState, .yellow)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 80, resetLabel: "14:20").colorState, .yellow)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 80.1, resetLabel: "14:20").colorState, .red)
    }

    func testSegmentCountUsesRemainingPercent() {
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 100, resetLabel: "14:20").filledSegments(total: 10), 0)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 95, resetLabel: "14:20").filledSegments(total: 10), 1)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 38, resetLabel: "14:20").filledSegments(total: 10), 6)
        XCTAssertEqual(QuotaWindow(label: "5小时", usedPercent: 0, resetLabel: "14:20").filledSegments(total: 10), 10)
    }

    func testTouchBarLayoutFitsCompactHeight() {
        XCTAssertLessThanOrEqual(QuotaTouchBarLayout.height, 30)
        XCTAssertLessThanOrEqual(QuotaTouchBarLayout.verticalPadding * 2 + QuotaTouchBarLayout.rowHeight * 2 + QuotaTouchBarLayout.rowSpacing, QuotaTouchBarLayout.height)
    }
}
