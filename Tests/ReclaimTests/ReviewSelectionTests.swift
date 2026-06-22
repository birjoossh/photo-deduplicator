import XCTest
@testable import Reclaim

@MainActor
final class ReviewSelectionTests: XCTestCase {

    private func makeScan() -> ScanResult {
        let a = Fixtures.asset("a", bytes: 100)
        let b = Fixtures.asset("b", bytes: 200)
        let c = Fixtures.asset("c", bytes: 300)
        let dup = ReviewGroup(
            id: "dup-a", category: .duplicates,
            members: [a, b, c], suggestedKeepID: "a", preCheckedIDs: ["b", "c"]
        )
        let s1 = Fixtures.asset("s1", bytes: 50, screenshot: true)
        let s2 = Fixtures.asset("s2", bytes: 60, screenshot: true)
        let shots = ReviewGroup(
            id: "junk-screenshots", category: .screenshots,
            members: [s1, s2], suggestedKeepID: nil, preCheckedIDs: ["s1", "s2"]
        )
        return ScanResult(groups: [dup, shots])
    }

    private func makeVM(store: Store? = nil) -> (ReviewViewModel, MockPhotoLibrary) {
        let lib = MockPhotoLibrary()
        let s = store ?? Store(defaults: freshDefaults())
        return (ReviewViewModel(scan: makeScan(), library: lib, store: s), lib)
    }

    private func freshDefaults() -> UserDefaults {
        let suite = "test.review.\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }

    func testInitialPreSelectionAndTotals() {
        let (vm, _) = makeVM()
        XCTAssertEqual(vm.totalMarkedCount, 4)                 // b,c,s1,s2
        XCTAssertEqual(vm.totalReclaimableBytes, 200 + 300 + 50 + 60)
        XCTAssertTrue(vm.isKept("a"))
        XCTAssertTrue(vm.isMarked("b"))
    }

    func testCannotMarkLastKeptInDuplicateGroup() {
        let (vm, _) = makeVM()
        let dup = vm.groups(in: .duplicates)[0]
        // Only "a" is kept; marking it must be blocked.
        XCTAssertFalse(vm.toggle("a", in: dup))
        XCTAssertTrue(vm.isKept("a"))
    }

    func testOverrideBestShotAfterKeepingAnother() {
        let (vm, _) = makeVM()
        let dup = vm.groups(in: .duplicates)[0]
        XCTAssertTrue(vm.toggle("b", in: dup))   // keep b too (now a,b kept)
        XCTAssertTrue(vm.toggle("a", in: dup))   // now allowed to delete a
        XCTAssertTrue(vm.isMarked("a"))
        XCTAssertTrue(vm.isKept("b"))
    }

    func testLiveTotalsUpdateOnToggle() {
        let (vm, _) = makeVM()
        let dup = vm.groups(in: .duplicates)[0]
        vm.toggle("b", in: dup)   // un-mark b → frees 200 less
        XCTAssertEqual(vm.totalMarkedCount, 3)
        XCTAssertEqual(vm.totalReclaimableBytes, 300 + 50 + 60)
    }

    func testJunkCategoryCanMarkEveryItem() {
        let (vm, _) = makeVM()
        let shots = vm.groups(in: .screenshots)[0]
        vm.toggle("s1", in: shots)  // keep s1
        XCTAssertTrue(vm.isKept("s1"))
        XCTAssertTrue(vm.toggle("s1", in: shots))  // mark again — allowed (no keep rule)
        XCTAssertTrue(vm.isMarked("s1"))
        XCTAssertTrue(vm.isMarked("s2"))
    }

    func testConfirmDeletePerformsSingleBatchedDelete() async {
        let (vm, lib) = makeVM()
        await vm.confirmDelete()
        XCTAssertEqual(lib.deletedIDs.count, 1, "exactly one batched PhotoKit change")
        XCTAssertEqual(Set(lib.deletedIDs[0]).count, 4)
        XCTAssertEqual(vm.lastDeleteOutcome, .completed)
        XCTAssertTrue(vm.groups.isEmpty, "deleted assets removed; groups collapse")
    }

    func testCancelledDeleteLeavesGroupsIntact() async {
        let lib = MockPhotoLibrary()
        lib.deleteOutcome = .cancelled
        let vm = ReviewViewModel(scan: makeScan(), library: lib, store: Store(defaults: freshDefaults()))
        await vm.confirmDelete()
        XCTAssertEqual(vm.lastDeleteOutcome, .cancelled)
        XCTAssertFalse(vm.groups.isEmpty)
        XCTAssertEqual(vm.totalMarkedCount, 4)
    }

    func testQuotaExceededPresentsPaywallInsteadOfDeleting() async {
        let defaults = freshDefaults()
        defaults.set(10, forKey: "reclaim.freeDeletesUsed")  // quota exhausted
        let (vm, lib) = makeVM(store: Store(defaults: defaults))
        await vm.confirmDelete()
        XCTAssertTrue(vm.showPaywall)
        XCTAssertTrue(lib.deletedIDs.isEmpty, "no deletion when gated")
    }

    func testFreeDeletesConsumedAfterSuccessfulDelete() async {
        let defaults = freshDefaults()
        let store = Store(defaults: defaults)
        let (vm, _) = makeVM(store: store)
        await vm.confirmDelete()
        XCTAssertEqual(store.entitlements.freeDeletesUsed, 4)
    }
}
