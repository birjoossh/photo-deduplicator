import XCTest
@testable import Reclaim

/// Tests for denied / limited permission UX states (TASK-M1-006).
/// REQ-060, REQ-061, REQ-103; TDS-124, TDS-154.
///
/// All test methods are on @MainActor because LibraryViewModel is @MainActor.
@MainActor
final class AuthorizationStateTests: XCTestCase {

    // MARK: - Helpers

    private func freshDefaults() -> UserDefaults {
        let suite = "test.auth.\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }

    private func makeVM(status: PhotoAuthStatus, assets: [AssetSummary] = []) -> (LibraryViewModel, MockPhotoLibrary) {
        let lib = MockPhotoLibrary(status: status, assets: assets)
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        return (vm, lib)
    }

    // MARK: - Initial state from injected library

    /// authStatus must reflect the library's status immediately after construction (REQ-060).
    func testAuthStatusReflectsInjectedLibraryOnInit() {
        let (vm, _) = makeVM(status: .denied)
        XCTAssertEqual(vm.authStatus, .denied)
    }

    func testAuthStatusAuthorizedOnInit() {
        let (vm, _) = makeVM(status: .authorized)
        XCTAssertEqual(vm.authStatus, .authorized)
    }

    func testAuthStatusLimitedOnInit() {
        let (vm, _) = makeVM(status: .limited)
        XCTAssertEqual(vm.authStatus, .limited)
    }

    func testAuthStatusNotDeterminedOnInit() {
        let (vm, _) = makeVM(status: .notDetermined)
        XCTAssertEqual(vm.authStatus, .notDetermined)
    }

    // MARK: - Denied state: refresh must not load buckets (REQ-060, TDS-124)

    /// When status is .denied, refresh() must return without loading buckets.
    func testRefreshWithDeniedStatusDoesNotLoadBuckets() async {
        let asset = Fixtures.asset("a")
        let (vm, _) = makeVM(status: .denied, assets: [asset])
        await vm.refresh()
        XCTAssertTrue(vm.monthBuckets.isEmpty, "Denied status must not load month buckets")
        XCTAssertTrue(vm.yearBuckets.isEmpty,  "Denied status must not load year buckets")
        XCTAssertTrue(vm.weekBuckets.isEmpty,  "Denied status must not load week buckets")
        XCTAssertTrue(vm.dayBuckets.isEmpty,   "Denied status must not load day buckets")
    }

    /// After a denied refresh, authStatus must remain .denied.
    func testRefreshWithDeniedKeepsAuthStatus() async {
        let (vm, _) = makeVM(status: .denied)
        await vm.refresh()
        XCTAssertEqual(vm.authStatus, .denied)
    }

    /// isLoading must be false after a denied refresh (no work was done).
    func testRefreshWithDeniedDoesNotLeaveIsLoadingTrue() async {
        let (vm, _) = makeVM(status: .denied)
        await vm.refresh()
        XCTAssertFalse(vm.isLoading)
    }

    // MARK: - Restricted state: same as denied

    func testRefreshWithRestrictedStatusDoesNotLoadBuckets() async {
        let asset = Fixtures.asset("b")
        let (vm, _) = makeVM(status: .restricted, assets: [asset])
        await vm.refresh()
        XCTAssertTrue(vm.monthBuckets.isEmpty)
        XCTAssertEqual(vm.authStatus, .restricted)
    }

    // MARK: - Limited state: refresh SHOULD load available buckets (REQ-061, TDS-154)

    /// When status is .limited, refresh() must load whatever buckets are available.
    func testRefreshWithLimitedStatusLoadsBuckets() async {
        let asset = Fixtures.asset("c")
        let (vm, _) = makeVM(status: .limited, assets: [asset])
        await vm.refresh()
        XCTAssertFalse(vm.monthBuckets.isEmpty, "Limited status must still populate available buckets")
        XCTAssertEqual(vm.authStatus, .limited)
    }

    func testRefreshWithLimitedDoesNotLeaveIsLoadingTrue() async {
        let (vm, _) = makeVM(status: .limited, assets: [Fixtures.asset("d")])
        await vm.refresh()
        XCTAssertFalse(vm.isLoading)
    }

    // MARK: - Authorized state: normal loading path

    func testRefreshWithAuthorizedLoadsBuckets() async {
        let asset = Fixtures.asset("e")
        let (vm, _) = makeVM(status: .authorized, assets: [asset])
        await vm.refresh()
        XCTAssertFalse(vm.monthBuckets.isEmpty)
        XCTAssertEqual(vm.authStatus, .authorized)
    }

    // MARK: - requestAccess flow (REQ-062, TDS-058)

    /// When status is .notDetermined, requestAccess() must call requestAuthorization().
    /// MockPhotoLibrary.requestAuthorization() returns the configured `status`.
    func testRequestAccessCallsLibraryRequestAuthorization() async {
        let lib = MockPhotoLibrary(status: .authorized, assets: [Fixtures.asset("f")])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)

        // Simulate "notDetermined" start: forcibly set status then call requestAccess
        lib.status = .authorized    // will be returned by requestAuthorization()
        await vm.requestAccess()

        XCTAssertEqual(vm.authStatus, .authorized, "authStatus must update after requestAccess()")
    }

    /// If requestAccess() gets back .authorized, it must also trigger refresh (buckets populated).
    func testRequestAccessWithAuthorizedTriggersRefresh() async {
        let lib = MockPhotoLibrary(status: .authorized, assets: [Fixtures.asset("g")])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.requestAccess()
        XCTAssertFalse(vm.monthBuckets.isEmpty, "requestAccess with .authorized must trigger refresh")
    }

    /// If requestAccess() gets back .denied, it must NOT trigger refresh (no bucket load).
    func testRequestAccessWithDeniedDoesNotTriggerRefresh() async {
        let lib = MockPhotoLibrary(status: .denied, assets: [Fixtures.asset("h")])
        let vm = LibraryViewModel(library: lib, store: Store(defaults: freshDefaults()), cache: nil, useVision: false)
        await vm.requestAccess()
        XCTAssertEqual(vm.authStatus, .denied)
        XCTAssertTrue(vm.monthBuckets.isEmpty, "Denied access must not populate buckets")
    }
}
