import XCTest
@testable import Reclaim
import DedupEngine

final class AnalysisEngineTests: XCTestCase {

    // MARK: 02 — clustering → duplicate groups, non-dups excluded

    func testGroupsNearIdenticalAndExcludesDistinct() async {
        let images = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient(),          // identical → same dHash as a
            "c": Fixtures.gradient(reversed: true)  // opposite → max hamming
        ]
        let assets = [
            Fixtures.asset("a", secondsAfterEpoch: 0),
            Fixtures.asset("b", secondsAfterEpoch: 5),
            Fixtures.asset("c", secondsAfterEpoch: 10)
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(Set(dups[0].members.map(\.id)), ["a", "b"])
        XCTAssertFalse(dups[0].members.contains { $0.id == "c" }, "distinct image not grouped")
    }

    // MARK: 03 — best-shot picks sharpest/highest-res; rest pre-checked

    func testBestShotAndPreSelection() async {
        let images = [
            "hi": Fixtures.sharp(),
            "mid": Fixtures.gradient(),
            "lo": Fixtures.flat()
        ]
        // Same burst forces clustering regardless of hash; vary quality.
        let assets = [
            Fixtures.asset("hi", width: 4000, height: 3000, burst: "B"),
            Fixtures.asset("mid", width: 2000, height: 1500, burst: "B"),
            Fixtures.asset("lo", width: 1000, height: 750, burst: "B")
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets)

        let dups = result.groups(in: .duplicates)
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(dups[0].suggestedKeepID, "hi", "sharpest+highest-res is the keep")
        XCTAssertFalse(dups[0].preCheckedIDs.contains("hi"))
        XCTAssertEqual(dups[0].preCheckedIDs, ["mid", "lo"])
    }

    // MARK: 06 — junk categories appear only when present, with per-item data

    func testJunkScreenshotsAndLargeVideos() async {
        let assets = [
            Fixtures.asset("ss", screenshot: true),
            Fixtures.asset("vid_big", kind: .video, bytes: Thresholds.largeVideoBytes + 1),
            Fixtures.asset("vid_small", kind: .video, bytes: 1_000_000)
        ]
        // No thumbnails needed for junk; images map empty (ss won't dHash-cluster).
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(["ss": Fixtures.gradient()]))
        let result = await engine.scan(assets: assets)

        XCTAssertTrue(result.categoriesPresent.contains(.screenshots))
        XCTAssertTrue(result.categoriesPresent.contains(.largeVideos))
        XCTAssertEqual(result.groups(in: .screenshots).first?.members.map(\.id), ["ss"])
        let bigVideos = result.groups(in: .largeVideos).first?.members.map(\.id)
        XCTAssertEqual(bigVideos, ["vid_big"], "small video below threshold excluded")
    }

    func testNoJunkCategoriesWhenNonePresent() async {
        let assets = [Fixtures.asset("a"), Fixtures.asset("b")]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader([
            "a": Fixtures.gradient(), "b": Fixtures.gradient(reversed: true)
        ]))
        let result = await engine.scan(assets: assets)
        XCTAssertFalse(result.categoriesPresent.contains(.screenshots))
        XCTAssertFalse(result.categoriesPresent.contains(.largeVideos))
    }

    // MARK: 07 — Vision Stage-2 splits a false-positive cluster

    func testVisionStage2SplitsCluster() async {
        let images = [
            "a": Fixtures.gradient(),
            "b": Fixtures.gradient(),
            "c": Fixtures.gradient()  // all hash-identical → one Stage-1 cluster of 3
        ]
        let assets = [
            Fixtures.asset("a", secondsAfterEpoch: 0),
            Fixtures.asset("b", secondsAfterEpoch: 2),
            Fixtures.asset("c", secondsAfterEpoch: 4)
        ]
        let loader = StubThumbnailLoader(images)

        // dHash-only: all three grouped (the false positive).
        let dhashOnly = await AnalysisEngine(thumbnailLoader: loader).scan(assets: assets)
        XCTAssertEqual(dhashOnly.groups(in: .duplicates).first?.members.count, 3)

        // With Vision: c is visually distinct → split out; {a,b} remains.
        let printer = StubFeaturePrinter(visualClass: ["a": 0, "b": 0, "c": 1])
        let engine = AnalysisEngine(thumbnailLoader: loader, featurePrinter: printer)
        let refined = await engine.scan(assets: assets)
        let dups = refined.groups(in: .duplicates)
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(Set(dups[0].members.map(\.id)), ["a", "b"])
    }

    // MARK: 05 — incremental cache reuse

    func testSecondScanReusesCacheAndSkipsLoads() async {
        let images = ["a": Fixtures.gradient(), "b": Fixtures.gradient()]
        let assets = [Fixtures.asset("a"), Fixtures.asset("b")]
        let loader = StubThumbnailLoader(images)
        let cache = StubCache()
        let engine = AnalysisEngine(thumbnailLoader: loader, cache: cache)

        let t1 = AnalysisEngine.Telemetry()
        _ = await engine.scan(assets: assets, telemetry: t1)
        XCTAssertEqual(loader.loadCount, 2)
        XCTAssertEqual(t1.freshlyAnalyzed, 2)
        XCTAssertEqual(t1.reusedFromCache, 0)

        let t2 = AnalysisEngine.Telemetry()
        _ = await engine.scan(assets: assets, telemetry: t2)
        XCTAssertEqual(loader.loadCount, 2, "no new thumbnail loads on rescan")
        XCTAssertEqual(t2.reusedFromCache, 2)
        XCTAssertEqual(t2.freshlyAnalyzed, 0)
    }

    func testChangedModificationDateInvalidatesCache() async {
        let images = ["a": Fixtures.gradient()]
        let loader = StubThumbnailLoader(images)
        let cache = StubCache()
        let engine = AnalysisEngine(thumbnailLoader: loader, cache: cache)

        _ = await engine.scan(assets: [Fixtures.asset("a", modified: 0)])
        XCTAssertEqual(loader.loadCount, 1)

        // Same id, different modificationDate → must re-analyze.
        let t = AnalysisEngine.Telemetry()
        _ = await engine.scan(assets: [Fixtures.asset("a", modified: 999)], telemetry: t)
        XCTAssertEqual(loader.loadCount, 2)
        XCTAssertEqual(t.freshlyAnalyzed, 1)
    }
}
