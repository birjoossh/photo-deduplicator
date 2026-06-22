import XCTest
@testable import Reclaim

final class EntitlementsGatingTests: XCTestCase {
    func testFreeQuotaAllowsUpToLimit() {
        let e = Entitlements(isPro: false, freeDeletesUsed: 0, freeQuota: 10)
        XCTAssertTrue(e.canDelete(count: 10))
        XCTAssertFalse(e.canDelete(count: 11))
    }

    func testConsumingFreeDeletesReducesRemaining() {
        var e = Entitlements(isPro: false, freeDeletesUsed: 0, freeQuota: 10)
        e = e.consumingFreeDeletes(4)
        XCTAssertEqual(e.freeDeletesRemaining, 6)
        XCTAssertTrue(e.canDelete(count: 6))
        XCTAssertFalse(e.canDelete(count: 7))
    }

    func testProUserIsNeverGatedAndQuotaUntouched() {
        let e = Entitlements(isPro: true, freeDeletesUsed: 10, freeQuota: 10)
        XCTAssertTrue(e.canDelete(count: 9999))
        XCTAssertEqual(e.consumingFreeDeletes(50), e) // no-op for Pro
    }

    func testZeroQuotaIsFullyGated() {
        let e = Entitlements(isPro: false, freeDeletesUsed: 0, freeQuota: 0)
        XCTAssertFalse(e.canDelete(count: 1))
        XCTAssertTrue(e.canDelete(count: 0))
    }

    func testConsumingNeverExceedsQuota() {
        let e = Entitlements(isPro: false, freeDeletesUsed: 8, freeQuota: 10)
            .consumingFreeDeletes(50)
        XCTAssertEqual(e.freeDeletesUsed, 10)
        XCTAssertEqual(e.freeDeletesRemaining, 0)
    }
}
