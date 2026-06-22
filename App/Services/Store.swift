import Foundation
import StoreKit

/// Pure, unit-testable representation of the user's entitlement + free-delete
/// quota. Gating decisions live here so they can be tested without StoreKit
/// (issue 09 / policy from issue 08).
struct Entitlements: Sendable, Equatable {
    /// True if any subscription is active OR lifetime is owned.
    var isPro: Bool
    /// Free deletes consumed so far (lifetime, persisted).
    var freeDeletesUsed: Int
    /// Free deletes allowed before the paywall (0 == fully gated).
    var freeQuota: Int

    init(isPro: Bool = false, freeDeletesUsed: Int = 0, freeQuota: Int = StoreConfig.freeDeleteQuota) {
        self.isPro = isPro
        self.freeDeletesUsed = freeDeletesUsed
        self.freeQuota = freeQuota
    }

    var freeDeletesRemaining: Int { max(0, freeQuota - freeDeletesUsed) }

    /// Whether deleting `count` assets is allowed without purchasing.
    func canDelete(count: Int) -> Bool {
        guard count > 0 else { return true }
        if isPro { return true }
        return count <= freeDeletesRemaining
    }

    /// Entitlements after consuming `count` free deletes (no-op for Pro users).
    func consumingFreeDeletes(_ count: Int) -> Entitlements {
        guard !isPro else { return self }
        var copy = self
        copy.freeDeletesUsed = min(freeQuota, freeDeletesUsed + count)
        return copy
    }
}

/// StoreKit 2 service: loads products, tracks entitlement, gates bulk delete.
/// Scanning/viewing are never gated (issue 09).
@MainActor
final class Store: ObservableObject {
    @Published private(set) var products: [Product] = []
    @Published private(set) var entitlements: Entitlements
    @Published private(set) var loadFailed = false

    private let freeDeletesKey = "reclaim.freeDeletesUsed"
    private let defaults: UserDefaults
    private var updatesTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let used = defaults.integer(forKey: freeDeletesKey)
        self.entitlements = Entitlements(isPro: false, freeDeletesUsed: used)
    }

    func start() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    await self.refreshEntitlement()
                }
            }
        }
        Task { await loadProducts() }
        Task { await refreshEntitlement() }
    }

    deinit { updatesTask?.cancel() }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: StoreConfig.allProductIDs)
            products = loaded.sorted { $0.price < $1.price }
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    func product(for id: String) -> Product? { products.first { $0.id == id } }

    @discardableResult
    func purchase(_ product: Product) async -> Bool {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlement()
                    return true
                }
                return false
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            return false
        }
    }

    func restorePurchases() async {
        try? await AppStore.sync()
        await refreshEntitlement()
    }

    /// Recomputes Pro status from current entitlements.
    func refreshEntitlement() async {
        var pro = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.revocationDate == nil {
                if transaction.productType == .nonConsumable
                    || transaction.productType == .autoRenewable {
                    pro = true
                }
            }
        }
        entitlements.isPro = pro
    }

    /// Records consumed free deletes after a successful free-tier deletion.
    func recordFreeDeletes(_ count: Int) {
        entitlements = entitlements.consumingFreeDeletes(count)
        defaults.set(entitlements.freeDeletesUsed, forKey: freeDeletesKey)
    }

    func canDelete(count: Int) -> Bool { entitlements.canDelete(count: count) }
}
