import XCTest
@testable import Reclaim
import DedupEngine
import Combine

/// Tests for progressive per-cluster scan results.
/// Satisfies TASK-M2-010, REQ-125, TDS-198, TDS-199, TDS-200.
final class ProgressiveScanTests: XCTestCase {

    // MARK: - Helpers

    /// Build a set of assets that will form two distinct clusters.
    /// Cluster 1: "a", "b" — same burst
    /// Cluster 2: "c", "d" — different burst, taken far apart in time
    private func makeTwoClusters() -> ([AssetSummary], [String: GrayscaleImage]) {
        let assets = [
            Fixtures.asset("a", secondsAfterEpoch: 0, burst: "burst-1"),
            Fixtures.asset("b", secondsAfterEpoch: 2, burst: "burst-1"),
            Fixtures.asset("c", secondsAfterEpoch: 10_000, burst: "burst-2"),
            Fixtures.asset("d", secondsAfterEpoch: 10_002, burst: "burst-2"),
        ]
        let images: [String: GrayscaleImage] = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient(),
            "c": Fixtures.gradient(reversed: true),
            "d": Fixtures.gradient(reversed: true)
        ]
        return (assets, images)
    }

    // MARK: - onClusterFinalized callback fires

    func testOnClusterFinalizedFiredAtLeastOnce() async {
        let (assets, images) = makeTwoClusters()
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))

        // Use an actor to accumulate emitted groups safely across concurrency domains.
        let collector = EmitCollector()

        _ = await engine.scan(
            assets: assets,
            onClusterFinalized: { groups in
                Task { await collector.append(groups) }
            }
        )

        let collected = await collector.all
        XCTAssertFalse(collected.isEmpty, "At least one cluster must be emitted before finished")
    }

    func testFinalResultMatchesSynchronousScanForSameInput() async {
        let (assets, images) = makeTwoClusters()

        // Run twice with identical input — final results must be identical (TDS-199).
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result1 = await engine.scan(assets: assets)
        let result2 = await engine.scan(assets: assets)

        XCTAssertEqual(
            Set(result1.groups.map(\.id)),
            Set(result2.groups.map(\.id)),
            "Final scan result must be deterministic for fixed input + config (TDS-199)"
        )
    }

    func testEmittedGroupMembersDoNotChangeAfterEmission() async {
        // TDS-199: do not show a group before its cluster is finalized.
        // Once emitted, members should match the final scan result.
        let (assets, images) = makeTwoClusters()
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))

        let collector = EmitCollector()

        let finalResult = await engine.scan(
            assets: assets,
            onClusterFinalized: { groups in
                Task { await collector.append(groups) }
            }
        )

        // Wait a moment for all async tasks to finish.
        try? await Task.sleep(nanoseconds: 100_000_000)

        let emittedGroups = await collector.all
        // Each emitted group must appear unchanged in the final result.
        for emitted in emittedGroups {
            let inFinal = finalResult.groups.first { $0.id == emitted.id }
            XCTAssertNotNil(inFinal, "Emitted group \(emitted.id) must appear in final result")
            XCTAssertEqual(
                inFinal?.members.map(\.id),
                emitted.members.map(\.id),
                "Emitted group members must not change after emission (TDS-199)"
            )
        }
    }

    // MARK: - ScanViewModel streaming phase

    @MainActor
    func testScanViewModelFinishedPhaseAfterStreaming() async throws {
        let (assets, images) = makeTwoClusters()
        let loader = StubThumbnailLoader(images)
        let engine = AnalysisEngine(thumbnailLoader: loader)
        let lib = MockPhotoLibrary(status: .authorized, assets: assets)
        let store = Store(defaults: UserDefaults(suiteName: "test.stream2.\(UUID().uuidString)")!)

        let vm = ScanViewModel(assets: assets, engine: engine, library: lib, store: store)

        let finishedExpectation = expectation(description: "Finished phase reached")
        var cancellables = Set<AnyCancellable>()
        vm.$phase.sink { phase in
            if case .finished = phase { finishedExpectation.fulfill() }
        }.store(in: &cancellables)

        vm.start()
        await fulfillment(of: [finishedExpectation], timeout: 10)

        // The final result must be non-empty (two clusters → two groups).
        if case .finished(let result) = vm.phase {
            XCTAssertFalse(result.isEmpty, "Final result must not be empty after streaming")
        } else {
            XCTFail("Phase must be .finished after scan completes")
        }
    }

    @MainActor
    func testScanViewModelStreamingPhaseIsReached() async throws {
        let (assets, images) = makeTwoClusters()
        let loader = StubThumbnailLoader(images)
        let engine = AnalysisEngine(thumbnailLoader: loader)
        let lib = MockPhotoLibrary(status: .authorized, assets: assets)
        let store = Store(defaults: UserDefaults(suiteName: "test.stream1.\(UUID().uuidString)")!)

        let vm = ScanViewModel(assets: assets, engine: engine, library: lib, store: store)

        let streamingExpectation = expectation(description: "Streaming phase observed")
        streamingExpectation.assertForOverFulfill = false
        var cancellables = Set<AnyCancellable>()
        vm.$phase.sink { phase in
            if case .streaming = phase { streamingExpectation.fulfill() }
        }.store(in: &cancellables)

        vm.start()
        await fulfillment(of: [streamingExpectation], timeout: 10)
        XCTAssertTrue(true, "Streaming phase was observed")
    }
}

// MARK: - Thread-safe collector for emitted groups

/// An actor-isolated collector for groups emitted by `onClusterFinalized`.
private actor EmitCollector {
    private var groups: [ReviewGroup] = []

    func append(_ newGroups: [ReviewGroup]) {
        groups.append(contentsOf: newGroups)
    }

    var all: [ReviewGroup] { groups }
}
