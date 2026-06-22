import Foundation

/// The selection handed from the Share Extension to the main app.
struct SharedSelection: Codable, Sendable, Equatable {
    var assetIdentifiers: [String]
    var createdAt: Date

    init(assetIdentifiers: [String], createdAt: Date = .now) {
        self.assetIdentifiers = assetIdentifiers
        self.createdAt = createdAt
    }
}

/// Reads/writes the share-handoff payload in the shared App Group container
/// (issue 11). Both the extension and the app talk to the same suite, so this is
/// the contract between them. Injectable `UserDefaults` keeps it unit-testable.
struct AppGroupBridge {
    static let selectionKey = "reclaim.sharedSelection"

    let defaults: UserDefaults

    /// Real bridge backed by the App Group suite. Falls back to `.standard`
    /// only if the suite is unavailable (e.g. entitlement missing in a test host).
    init(suiteName: String = AppConfig.appGroupID) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func writeSelection(_ selection: SharedSelection) {
        guard let data = try? JSONEncoder().encode(selection) else { return }
        defaults.set(data, forKey: Self.selectionKey)
    }

    /// Reads and clears the pending selection (consumed once by the main app).
    func consumeSelection() -> SharedSelection? {
        guard let data = defaults.data(forKey: Self.selectionKey) else { return nil }
        defaults.removeObject(forKey: Self.selectionKey)
        return try? JSONDecoder().decode(SharedSelection.self, from: data)
    }

    func peekSelection() -> SharedSelection? {
        guard let data = defaults.data(forKey: Self.selectionKey) else { return nil }
        return try? JSONDecoder().decode(SharedSelection.self, from: data)
    }
}
