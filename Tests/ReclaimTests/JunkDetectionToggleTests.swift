import XCTest
@testable import Reclaim
import DedupEngine

/// Tests for the Settings-backed junk detection toggle (TASK-M4-005).
/// Verifies REQ-126, TDS-208, REQ-066, REQ-081 (default ON, existing behaviour preserved).
final class JunkDetectionToggleTests: XCTestCase {

    // MARK: - Helpers

    private func freshDefaults(registerDefaults: Bool = true) -> UserDefaults {
        let suite = "test.junk.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        if registerDefaults { AppSettings.registerDefaults(in: defaults) }
        return defaults
    }

    // MARK: - Default is ON

    func testJunkToggleDefaultIsOn() {
        // Use a fresh suite with no prior value to test the default registration.
        let defaults = freshDefaults(registerDefaults: true)
        XCTAssertTrue(AppSettings.junkDetectionEnabled(in: defaults),
                      "junkDetectionEnabled must default to true (REQ-066, REQ-081, TDS-208)")
    }

    func testJunkToggleDefaultIsOnWhenKeyAbsent() {
        // Without calling registerDefaults, the key is absent → bool(forKey:) returns false.
        // registerDefaults() must be called to set the default; verify it does so.
        let defaults = UserDefaults(suiteName: "test.junk.absent.\(UUID().uuidString)")!
        // Before registration, the key is absent → returns false (UserDefaults default).
        // After registration, it returns true.
        AppSettings.registerDefaults(in: defaults)
        XCTAssertTrue(AppSettings.junkDetectionEnabled(in: defaults),
                      "After registerDefaults, junkDetectionEnabled must be true")
    }

    // MARK: - Junk groups when enabled

    func testJunkGroupsProducedWhenEnabled() async {
        let assets = [
            Fixtures.asset("ss", screenshot: true),
            Fixtures.asset("vid_big", kind: .video, bytes: Thresholds.largeVideoBytes + 1),
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(["ss": Fixtures.gradient()]))
        let result = await engine.scan(assets: assets, junkDetectionEnabled: true)

        XCTAssertTrue(result.categoriesPresent.contains(.screenshots),
                      "Screenshots group must appear when junk detection is enabled (REQ-066)")
        XCTAssertTrue(result.categoriesPresent.contains(.largeVideos),
                      "largeVideos group must appear when junk detection is enabled (REQ-081)")
    }

    // MARK: - No junk groups when disabled

    func testNoJunkGroupsWhenDisabled() async {
        let assets = [
            Fixtures.asset("ss", screenshot: true),
            Fixtures.asset("vid_big", kind: .video, bytes: Thresholds.largeVideoBytes + 1),
            // Two near-identical images to verify duplicate groups are still produced.
            Fixtures.asset("img1", secondsAfterEpoch: 0, burst: "B"),
            Fixtures.asset("img2", secondsAfterEpoch: 1, burst: "B"),
        ]
        let images: [String: GrayscaleImage] = [
            "ss": Fixtures.gradient(),
            "img1": Fixtures.gradient(),
            "img2": Fixtures.gradient()
        ]
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader(images))
        let result = await engine.scan(assets: assets, junkDetectionEnabled: false)

        XCTAssertFalse(result.categoriesPresent.contains(.screenshots),
                       "Screenshots group must NOT appear when junk detection is disabled (TDS-208)")
        XCTAssertFalse(result.categoriesPresent.contains(.largeVideos),
                       "largeVideos group must NOT appear when junk detection is disabled (TDS-208)")
        // Duplicate detection must be unaffected by the toggle.
        XCTAssertFalse(result.groups(in: .duplicates).isEmpty,
                       "Duplicate groups must still be detected when junk detection is off (TDS-208)")
    }

    // MARK: - Junk preselection unchanged when enabled (TASK-M4-004 did not touch junk path)

    func testJunkPreselectionUnchangedForJunkGroupsWhenEnabled() async {
        let ss = Fixtures.asset("ss1", screenshot: true)
        let ss2 = Fixtures.asset("ss2", screenshot: true)
        let engine = AnalysisEngine(thumbnailLoader: StubThumbnailLoader([
            "ss1": Fixtures.gradient(), "ss2": Fixtures.gradient(reversed: true)
        ]))
        let result = await engine.scan(assets: [ss, ss2], junkDetectionEnabled: true)

        let screenshots = result.groups(in: .screenshots)
        XCTAssertFalse(screenshots.isEmpty, "Screenshot group must be present")
        if let group = screenshots.first {
            XCTAssertEqual(group.preCheckedIDs, Set(group.members.map(\.id)),
                           "Junk group must pre-check ALL members (TASK-M4-004 did not change junk path)")
        }
    }
}
