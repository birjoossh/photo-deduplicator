import SwiftUI
import StoreKit

/// Freemium paywall presented at the delete moment (issue 09). Scanning/viewing
/// are always free; this gates bulk delete beyond the free quota.
struct PaywallView: View {
    /// Called when a purchase completes successfully. Used by the caller to emit
    /// the `purchaseCompleted` observability event (TDS-133, TASK-M3-005).
    var onPurchaseCompleted: (() -> Void)? = nil

    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var purchasing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 56))
                        .foregroundStyle(.tint)
                    Text("Unlock Reclaim Pro")
                        .font(.title.bold())
                    Text("You've used your free deletes. Unlock unlimited cleanup to keep reclaiming storage.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    featureList

                    if store.loadFailed {
                        Text("Couldn't load products. Check your connection and try again.")
                            .font(.caption).foregroundStyle(.red)
                    }

                    ForEach(store.products, id: \.id) { product in
                        Button {
                            Task {
                                purchasing = true
                                let ok = await store.purchase(product)
                                purchasing = false
                                if ok {
                                    // TDS-133: purchaseCompleted callback fires on successful purchase.
                                    onPurchaseCompleted?()
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(product.displayName).font(.headline)
                                    Text(product.description).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(product.displayPrice).font(.headline)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(purchasing)
                    }

                    Button("Restore Purchases") {
                        Task { await store.restorePurchases(); if store.entitlements.isPro { dismiss() } }
                    }
                    .font(.subheadline)

                    Text("Your photos are never uploaded. Subscriptions auto-renew; cancel anytime.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    private var featureList: some View {
        VStack(alignment: .leading, spacing: 10) {
            paywallFeature("Unlimited bulk delete")
            paywallFeature("Duplicate & near-duplicate cleanup")
            paywallFeature("Screenshot & large-video junk removal")
            paywallFeature("100% on-device — nothing uploaded")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    private func paywallFeature(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .foregroundStyle(.primary)
            .font(.subheadline)
    }
}
