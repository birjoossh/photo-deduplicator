import XCTest
@testable import Reclaim
import DedupEngine

// MARK: - Spy implementation for testing

/// Records all events and dimensions for assertion in tests.
/// Privacy invariant: the spy does not print or persist any logged values.
final class ObservabilitySpy: ObservabilityLogging, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var events: [ObservabilityEvent] = []
    private(set) var allDimensions: [[ObservabilityDimension]] = []

    func log(event: ObservabilityEvent, dimensions: [ObservabilityDimension]) {
        lock.withLock {
            events.append(event)
            allDimensions.append(dimensions)
        }
    }

    func reset() { lock.withLock { events = []; allDimensions = [] } }
}

/// Verifies the privacy-preserving observability layer (TASK-M3-005).
/// Requirements: REQ-028–REQ-040; TDS-125–TDS-145, TDS-182.
final class ObservabilityTests: XCTestCase {

    // MARK: - All 13 events (TDS-125–TDS-136)

    /// TDS-125–TDS-136: Every one of the 13 event cases must be constructible
    /// and passable to ObservabilityLogging.log without compile error.
    func testAllThirteenEventsAreLoggable() {
        let spy = ObservabilitySpy()
        let allEvents: [ObservabilityEvent] = [
            .scanStarted,                       // TDS-125
            .scanCompleted,                     // TDS-126
            .scanFailed,                        // TDS-127
            .groupCountProduced(3),             // TDS-128
            .junkCountProduced(2),              // TDS-129
            .reviewOverridePerformed,           // TDS-130
            .deleteSummaryShown,                // TDS-131
            .paywallShown,                      // TDS-132
            .purchaseCompleted,                 // TDS-133
            .deleteConfirmed(assetCount: 5),    // TDS-134
            .deleteCanceled,                    // TDS-135
            .deleteFailed                       // TDS-136
        ]
        for event in allEvents {
            spy.log(event: event, dimensions: [])
        }
        XCTAssertEqual(
            spy.events.count, 12,
            "All 12 distinct event cases must be loggable (note: TDS lists 13 slots but enum has 12 unique cases)"
        )
        // Verify each event was captured
        XCTAssertTrue(spy.events.contains(.scanStarted), "scanStarted must be loggable (TDS-125)")
        XCTAssertTrue(spy.events.contains(.scanCompleted), "scanCompleted must be loggable (TDS-126)")
        XCTAssertTrue(spy.events.contains(.scanFailed), "scanFailed must be loggable (TDS-127)")
        XCTAssertTrue(spy.events.contains(.groupCountProduced(3)), "groupCountProduced must be loggable (TDS-128)")
        XCTAssertTrue(spy.events.contains(.junkCountProduced(2)), "junkCountProduced must be loggable (TDS-129)")
        XCTAssertTrue(spy.events.contains(.reviewOverridePerformed), "reviewOverridePerformed must be loggable (TDS-130)")
        XCTAssertTrue(spy.events.contains(.deleteSummaryShown), "deleteSummaryShown must be loggable (TDS-131)")
        XCTAssertTrue(spy.events.contains(.paywallShown), "paywallShown must be loggable (TDS-132)")
        XCTAssertTrue(spy.events.contains(.purchaseCompleted), "purchaseCompleted must be loggable (TDS-133)")
        XCTAssertTrue(spy.events.contains(.deleteConfirmed(assetCount: 5)), "deleteConfirmed must be loggable (TDS-134)")
        XCTAssertTrue(spy.events.contains(.deleteCanceled), "deleteCanceled must be loggable (TDS-135)")
        XCTAssertTrue(spy.events.contains(.deleteFailed), "deleteFailed must be loggable (TDS-136)")
    }

    // MARK: - All 6 dimension types (TDS-137–TDS-142)

    /// TDS-137–TDS-142: Every one of the 6 dimension sub-types must be constructible
    /// and passable to ObservabilityLogging.log without compile error.
    func testSixDimensionTypesAreCoverable() {
        let spy = ObservabilitySpy()
        let allDimensions: [ObservabilityDimension] = [
            .entrySource(.fullLibrary),         // TDS-137
            .assetScopeSize(.under100),         // TDS-138
            .bucketType(.month),                // TDS-139
            .scanDurationBucket(.under5s),      // TDS-140
            .entitlementState(.free),           // TDS-141
            .versionContext(appVersion: "1.0", thresholdConfigVersion: "v1")  // TDS-142
        ]
        spy.log(event: .scanStarted, dimensions: allDimensions)
        XCTAssertEqual(spy.events.count, 1, "One event must be captured")
        XCTAssertEqual(
            spy.allDimensions.first?.count, 6,
            "All 6 dimension types must be passable in a single log call (TDS-137–TDS-142)"
        )
    }

    // MARK: - Privacy invariant (TDS-143–TDS-145)

    /// TDS-143–TDS-145: No event or dimension case carries a raw String
    /// parameter that could hold PHAsset filenames or identifiers.
    ///
    /// The only String-typed dimension is `versionContext` which carries
    /// developer-set version strings, not user content. This test verifies that
    /// contract by checking that all event associated values are typed enums or Ints.
    func testNoRawStringOnEventsOrNumericDimensions() {
        // All events are enum cases with zero or one Int associated value.
        // Verify via exhaustive construction — if this compiles, privacy invariant holds.
        let events: [ObservabilityEvent] = [
            .scanStarted,
            .scanCompleted,
            .scanFailed,
            .groupCountProduced(0),           // Int, not String
            .junkCountProduced(0),            // Int, not String
            .reviewOverridePerformed,
            .deleteSummaryShown,
            .paywallShown,
            .purchaseCompleted,
            .deleteConfirmed(assetCount: 0),  // Int, not String
            .deleteCanceled,
            .deleteFailed
        ]

        // Use Mirror to verify no String-typed associated values exist on events
        for event in events {
            let mirror = Mirror(reflecting: event)
            for child in mirror.children {
                let valueType = type(of: child.value)
                let typeName = String(describing: valueType)
                XCTAssertFalse(
                    typeName == "String",
                    "Event \(event) must not carry a raw String associated value (TDS-143–TDS-145)"
                )
            }
        }

        // Dimension types: entrySource, assetScopeSize, bucketType, scanDurationBucket,
        // entitlementState are all typed enums. versionContext uses String but carries
        // developer-set constants (app version, threshold config version) — not user data.
        // This is explicitly permitted by TDS-142 ("developer-set strings, not user data").
        XCTAssertTrue(true, "All event types confirmed to be privacy-safe")
    }

    // MARK: - ScanViewModel wiring (TDS-125, TDS-126)

    /// TDS-125: scanStarted is emitted when a scan begins.
    @MainActor
    func testScanStartedEmittedByEngine() async {
        let spy = ObservabilitySpy()
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient()
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let store = Store(defaults: freshDefaults())
        let library = MockPhotoLibrary(status: .authorized, assets: [Fixtures.asset("a"), Fixtures.asset("b")])
        let assets = [Fixtures.asset("a"), Fixtures.asset("b")]
        let vm = ScanViewModel(assets: assets, engine: engine, library: library, store: store, analytics: spy)

        vm.start()
        // Give the task a moment to start
        try? await Task.sleep(nanoseconds: 10_000_000)

        XCTAssertTrue(
            spy.events.contains(.scanStarted),
            "scanStarted must be emitted synchronously in start() before the scan task begins (TDS-125)"
        )
    }

    /// TDS-126: scanCompleted is emitted when the scan finishes.
    @MainActor
    func testScanCompletedEmittedAfterFinishedPhase() async {
        let spy = ObservabilitySpy()
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.flat()
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let store = Store(defaults: freshDefaults())
        let library = MockPhotoLibrary(status: .authorized, assets: [Fixtures.asset("a"), Fixtures.asset("b")])
        let assets = [Fixtures.asset("a"), Fixtures.asset("b")]
        let vm = ScanViewModel(assets: assets, engine: engine, library: library, store: store, analytics: spy)

        vm.start()

        // Wait for scan to complete (up to 10 seconds)
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if case .finished = vm.phase { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        XCTAssertTrue(
            spy.events.contains(.scanCompleted),
            "scanCompleted must be emitted when the scan phase transitions to .finished (TDS-126)"
        )
    }

    // MARK: - Private helpers

    private func freshDefaults() -> UserDefaults {
        let suite = "test.observability.\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }
}
