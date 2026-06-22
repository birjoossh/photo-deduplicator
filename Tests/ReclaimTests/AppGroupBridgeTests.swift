import XCTest
@testable import Reclaim

final class AppGroupBridgeTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "test.appgroup.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        d.removePersistentDomain(forName: suite)
        return d
    }

    func testWriteThenConsumeRoundTrips() {
        let bridge = AppGroupBridge(defaults: makeDefaults())
        let selection = SharedSelection(assetIdentifiers: ["id1", "id2", "id3"])
        bridge.writeSelection(selection)

        let read = bridge.consumeSelection()
        XCTAssertEqual(read?.assetIdentifiers, ["id1", "id2", "id3"])
    }

    func testConsumeClearsPayload() {
        let bridge = AppGroupBridge(defaults: makeDefaults())
        bridge.writeSelection(SharedSelection(assetIdentifiers: ["x"]))
        _ = bridge.consumeSelection()
        XCTAssertNil(bridge.consumeSelection(), "selection should be consumed exactly once")
    }

    func testPeekDoesNotClear() {
        let bridge = AppGroupBridge(defaults: makeDefaults())
        bridge.writeSelection(SharedSelection(assetIdentifiers: ["y"]))
        XCTAssertEqual(bridge.peekSelection()?.assetIdentifiers, ["y"])
        XCTAssertEqual(bridge.peekSelection()?.assetIdentifiers, ["y"])
    }

    /// The extension writes the payload via a default `JSONEncoder` on a struct
    /// of the same shape; verify the app decodes it (issue 11 contract).
    func testDecodesExtensionShapedPayload() throws {
        struct ExtensionPayload: Codable { var assetIdentifiers: [String]; var createdAt: Date }
        let defaults = makeDefaults()
        let data = try JSONEncoder().encode(ExtensionPayload(assetIdentifiers: ["a", "b"], createdAt: Date()))
        defaults.set(data, forKey: AppGroupBridge.selectionKey)

        let bridge = AppGroupBridge(defaults: defaults)
        XCTAssertEqual(bridge.consumeSelection()?.assetIdentifiers, ["a", "b"])
    }
}
