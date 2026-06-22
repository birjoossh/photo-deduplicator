import XCTest
@testable import Reclaim

/// Tests for `ReviewViewModel.setKeep(_:in:)` — the keep-override affordance.
/// Satisfies TASK-M2-009, TDS-197, TDS-091, TDS-092.
@MainActor
final class KeepOverrideTests: XCTestCase {

    // MARK: - Fixtures

    private func makeDupGroup(keepID: String = "a") -> ReviewGroup {
        let a = Fixtures.asset("a", bytes: 100)
        let b = Fixtures.asset("b", bytes: 200)
        let c = Fixtures.asset("c", bytes: 300)
        return ReviewGroup(
            id: "dup-\(keepID)",
            category: .duplicates,
            members: [a, b, c],
            suggestedKeepID: keepID,
            preCheckedIDs: Set(["a", "b", "c"].filter { $0 != keepID })
        )
    }

    private func makeVM(group: ReviewGroup) -> ReviewViewModel {
        let lib = MockPhotoLibrary()
        let defaults = UserDefaults(suiteName: "test.keep.\(UUID().uuidString)")!
        let store = Store(defaults: defaults)
        let scan = ScanResult(groups: [group])
        return ReviewViewModel(scan: scan, library: lib, store: store)
    }

    // MARK: - setKeep basic invariants

    func testSetKeepMakesTargetAssetTheOnlyKept() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)
        // Initially: "a" is kept, "b" and "c" are marked.
        XCTAssertTrue(vm.isKept("a"))
        XCTAssertTrue(vm.isMarked("b"))
        XCTAssertTrue(vm.isMarked("c"))

        // Override: make "b" the kept photo.
        vm.setKeep("b", in: group)

        XCTAssertTrue(vm.isKept("b"), "b should now be kept")
        XCTAssertTrue(vm.isMarked("a"), "a should now be marked for deletion")
        XCTAssertTrue(vm.isMarked("c"), "c should remain marked for deletion")
    }

    func testSetKeepKeepAtLeastOneInvariant() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)

        vm.setKeep("c", in: group)

        let keptInGroup = group.members.filter { vm.isKept($0.id) }
        XCTAssertEqual(keptInGroup.count, 1, "Exactly one asset must be kept after setKeep")
        XCTAssertEqual(keptInGroup[0].id, "c")
    }

    func testSetKeepDoesNotModifyGroupMembership() {
        // TDS-197: ReviewGroup.members must not change when setKeep is called.
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)
        let membersBefore = group.members.map(\.id)

        vm.setKeep("b", in: group)

        // The original group's members are unchanged (it's a value type).
        XCTAssertEqual(group.members.map(\.id), membersBefore,
                       "ReviewGroup.members must not change (TDS-197, TDS-009)")
        // The ViewModel's groups still contain the same group.
        XCTAssertEqual(vm.groups(in: .duplicates).first?.members.map(\.id), membersBefore)
    }

    func testSetKeepOnNonExistentIDIsNoOp() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)
        let markedBefore = vm.markedForDeletion

        vm.setKeep("nonexistent", in: group)

        XCTAssertEqual(vm.markedForDeletion, markedBefore, "setKeep with unknown id must be a no-op")
    }

    func testSetKeepOnJunkGroupIsNoOp() {
        let s1 = Fixtures.asset("s1", bytes: 50, screenshot: true)
        let junkGroup = ReviewGroup(
            id: "junk-screenshots",
            category: .screenshots,
            members: [s1],
            suggestedKeepID: nil,
            preCheckedIDs: ["s1"]
        )
        let lib = MockPhotoLibrary()
        let defaults = UserDefaults(suiteName: "test.keep.junk.\(UUID().uuidString)")!
        let store = Store(defaults: defaults)
        let vm = ReviewViewModel(scan: ScanResult(groups: [junkGroup]), library: lib, store: store)
        let markedBefore = vm.markedForDeletion

        vm.setKeep("s1", in: junkGroup)

        XCTAssertEqual(vm.markedForDeletion, markedBefore, "setKeep on junk group must be a no-op")
    }

    // MARK: - setKeep atomicity

    func testSetKeepIsAtomicNoPartialState() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)

        vm.setKeep("b", in: group)

        // Immediately after setKeep, exactly one asset must be kept.
        let keptCount = group.members.filter { vm.isKept($0.id) }.count
        XCTAssertEqual(keptCount, 1,
                       "setKeep must be atomic: exactly one kept immediately after call")
    }

    func testSetKeepOnCurrentlyKeptPhotoIsIdempotent() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)
        // "a" is already the kept photo.
        vm.setKeep("a", in: group)
        // Still one kept.
        let keptCount = group.members.filter { vm.isKept($0.id) }.count
        XCTAssertEqual(keptCount, 1)
        XCTAssertTrue(vm.isKept("a"))
    }

    // MARK: - Live totals update after setKeep

    func testTotalsUpdateAfterSetKeep() {
        let group = makeDupGroup(keepID: "a")
        let vm = makeVM(group: group)
        let initialMarked = vm.totalMarkedCount  // b + c = 2

        vm.setKeep("b", in: group)
        // Now a and c are marked, b is kept. Total should still be 2.
        XCTAssertEqual(vm.totalMarkedCount, initialMarked,
                       "Total marked count must stay the same after setKeep in a 3-member group")
    }
}
