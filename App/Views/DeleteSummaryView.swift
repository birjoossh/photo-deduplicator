import SwiftUI

/// Pre-delete summary + confirmation, with the paywall moment (issues 04 + 09).
struct DeleteSummaryView: View {
    @ObservedObject var reviewVM: ReviewViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "trash.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.red)

            VStack(spacing: 6) {
                Text("\(reviewVM.totalMarkedCount) photos")
                    .font(.largeTitle.bold())
                Text("frees up about \(ByteFormat.string(reviewVM.totalReclaimableBytes))")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            Label {
                Text("Deleted photos move to **Recently Deleted** and can be restored for 30 days.")
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)

            if !reviewVM.store.entitlements.isPro {
                Text("Free deletes remaining: \(reviewVM.store.entitlements.freeDeletesRemaining)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = reviewVM.deleteError {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            Spacer()

            Button {
                Task { await reviewVM.confirmDelete() }
            } label: {
                if reviewVM.isDeleting {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    Text("Delete \(reviewVM.totalMarkedCount) Photos").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.large)
            .disabled(reviewVM.totalMarkedCount == 0 || reviewVM.isDeleting)
            .padding(.horizontal)
            .padding(.bottom)
        }
        .navigationTitle("Confirm Cleanup")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // TDS-131: emit deleteSummaryShown when this screen becomes visible (REQ-029).
            reviewVM.deleteSummaryWillAppear()
        }
        .sheet(isPresented: $reviewVM.showPaywall) {
            PaywallView(onPurchaseCompleted: { reviewVM.purchaseCompleted() })
                .environmentObject(reviewVM.store)
        }
        .onChange(of: reviewVM.lastDeleteOutcome) { _, outcome in
            if outcome == .completed { dismiss() }
        }
        .onDisappear {
            // TDS-135: emit deleteCanceled when the sheet is dismissed without confirming
            // deletion (REQ-036). Guard against the success path so the event fires only
            // on cancel / swipe-down, not after a completed delete.
            if reviewVM.lastDeleteOutcome != .completed {
                reviewVM.cancelDelete()
            }
        }
    }
}
