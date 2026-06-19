import XCTest
@testable import CodexQuotaBar

final class QuotaStoreTests: XCTestCase {
    func testFailedRefreshPreservesSnapshot() {
        let store = QuotaStore()
        let snapshot = QuotaSnapshot(
            fiveHour: QuotaWindow(label: "5小时", usedPercent: 40, resetLabel: "14:20"),
            weekly: QuotaWindow(label: "周限额", usedPercent: 20, resetLabel: "周一"),
            updatedAt: Date(timeIntervalSince1970: 100)
        )

        store.applySuccess(snapshot)
        store.applyFailure("更新失败")

        XCTAssertEqual(store.snapshot, snapshot)
        XCTAssertEqual(store.latestError, "更新失败")
    }
}
