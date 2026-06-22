import XCTest
@testable import Reclaim

/// Tests for large-group UX defaults: collapsed state, expansion, keep-all.
/// Satisfies TASK-M2-007, REQ-108, REQ-109, TDS-089, TDS-091, TDS-118.
@MainActor
final class LargeGroupUXTests: XCTestCase {

    private let threshold = PresentationConfig.largeGroupCollapseThreshold

    // MARK: - Fixtures

    private func makeGroup(id: String, size: Int, category: ReviewCategory = .duplicates) -> ReviewGroup {
        let members = (0..<size).map { Fixtures.asset("\(id)-\($0)", bytes: Int64(100 * ($0 + 1))) }
        let keepID = members.first!.id
        let preChecked = Set(members.dropFirst().map(\.id))
        return ReviewGroup(
            id: id,
            category: category,
            members: members,
            suggestedKeepID: category.suggestsKeep ? keepID : nil,
            preCheckedIDs: preChecked
        )
    }

    private func makeVM(groups: [ReviewGroup]) -> ReviewViewModel {
        let lib = MockPhotoLibrary()
        let defaults = UserDefaults(suiteName: "test.ux.\(UUID().uuidString)")!
        let store = Store(defaults: defaults)
        return ReviewViewModel(scan: ScanResult(groups: groups), library: lib, store: store)
    }

    // MARK: - Large-group collapse default (REQ-108)

    func testSmallGroupDefaultsToExpanded() {
        let group = makeGroup(id: "small", size: threshold)  // exactly at threshold → not large
        let vm = makeVM(groups: [group])
        XCTAssertTrue(vm.isExpanded[group.id, default: true],
                      "Group at the threshold must default to expanded")
    }

    func testLargeGroupDefaultsToCollapsed() {
        let group = makeGroup(id: "large", size: threshold + 1)  // one over → large
        XCTAssertTrue(group.isLargeGroup, "Group with > threshold members must be large")
        let vm = makeVM(groups: [group])
        XCTAssertFalse(vm.isExpanded[group.id, default: true],
                       "Large group must default to collapsed (DECISIONS.md ADR)")
    }

    func testCollapseThresholdIsNamedConstant() {
        // TDS-103: no magic numbers. The threshold must be a named constant.
        XCTAssertGreaterThan(PresentationConfig.largeGroupCollapseThreshold, 0,
                             "largeGroupCollapseThreshold must be a positive named constant")
        XCTAssertEqual(PresentationConfig.largeGroupCollapseThreshold, 5,
                       "Current threshold per DECISIONS.md ADR is 5")
    }

    // MARK: - Expansion toggle

    func testToggleExpandsCollapsedGroup() {
        let group = makeGroup(id: "large", size: threshold + 1)
        let vm = makeVM(groups: [group])
        XCTAssertFalse(vm.isExpanded[group.id, default: true])

        vm.toggleExpansion(of: group.id)
        XCTAssertTrue(vm.isExpanded[group.id, default: false])
    }

    func testToggleCollapsesExpandedGroup() {
        let group = makeGroup(id: "small", size: 3)
        let vm = makeVM(groups: [group])
        XCTAssertTrue(vm.isExpanded[group.id, default: true])

        vm.toggleExpansion(of: group.id)
        XCTAssertFalse(vm.isExpanded[group.id, default: true])
    }

    func testExpandExplicitlySetsExpanded() {
        let group = makeGroup(id: "large", size: threshold + 1)
        let vm = makeVM(groups: [group])
        XCTAssertFalse(vm.isExpanded[group.id, default: true])

        vm.expand(group.id)
        XCTAssertTrue(vm.isExpanded[group.id, default: false])
    }

    // MARK: - Keep-all (REQ-109)

    func testKeepAllRemovesAllMembersFromMarkedForDeletion() {
        let group = makeGroup(id: "dup", size: 4)
        let vm = makeVM(groups: [group])
        // Initial state: all non-keep members are marked.
        XCTAssertGreaterThan(vm.markedCount(in: group), 0)

        vm.keepAll(in: group)

        XCTAssertEqual(vm.markedCount(in: group), 0,
                       "keepAll must remove all group members from markedForDeletion")
    }

    func testKeepAllDoesNotChangeGroupMembership() {
        let group = makeGroup(id: "dup", size: 4)
        let vm = makeVM(groups: [group])
        let membersBefore = group.members.map(\.id)

        vm.keepAll(in: group)

        // TDS-009, TDS-197: members list must not change.
        XCTAssertEqual(vm.groups(in: .duplicates).first?.members.map(\.id), membersBefore)
    }

    func testKeepAllUpdatesTotals() {
        let group = makeGroup(id: "dup", size: 4)
        let vm = makeVM(groups: [group])
        let initialTotal = vm.totalMarkedCount

        vm.keepAll(in: group)

        XCTAssertLessThan(vm.totalMarkedCount, initialTotal,
                          "Total marked count must decrease after keepAll")
        XCTAssertEqual(vm.totalMarkedCount, 0,
                       "No assets should remain marked after keepAll in a single-group scan")
    }

    func testKeepAllThenToggleAllowsReSelectingForDeletion() {
        let group = makeGroup(id: "dup", size: 3)
        let vm = makeVM(groups: [group])

        vm.keepAll(in: group)
        XCTAssertEqual(vm.markedCount(in: group), 0)

        // After keepAll, toggling a non-sole-member should be allowed.
        let memberID = group.members[1].id
        let toggled = vm.toggle(memberID, in: group)
        XCTAssertTrue(toggled, "toggle must succeed after keepAll since other members are kept")
        XCTAssertTrue(vm.isMarked(memberID))
    }

    func testKeepAllOnLargeGroupClearsAll() {
        let group = makeGroup(id: "big", size: threshold + 3)
        let vm = makeVM(groups: [group])

        vm.keepAll(in: group)

        XCTAssertEqual(vm.markedCount(in: group), 0)
    }

    // MARK: - isLargeGroup property on ReviewGroup

    func testReviewGroupIsLargeGroupProperty() {
        let large = makeGroup(id: "large", size: threshold + 1)
        let small = makeGroup(id: "small", size: threshold)
        XCTAssertTrue(large.isLargeGroup)
        XCTAssertFalse(small.isLargeGroup)
    }
}
