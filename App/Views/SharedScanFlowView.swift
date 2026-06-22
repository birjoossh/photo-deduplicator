import SwiftUI

/// Entry point for a share-sheet selection handed off from the extension
/// (issue 11). Builds a scan scoped to exactly the shared assets and reuses the
/// same review/summary/delete flow.
struct SharedScanFlowView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var scanVM: ScanViewModel?

    var body: some View {
        NavigationStack {
            Group {
                if let scanVM {
                    SharedScanInner(scanVM: scanVM)
                } else {
                    ProgressView("Preparing selection…")
                }
            }
            .navigationTitle("Shared Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .task {
                if scanVM == nil {
                    let vm = await model.makeSharedScanViewModel()
                    scanVM = vm
                    vm?.start()
                }
            }
        }
    }
}

private struct SharedScanInner: View {
    @ObservedObject var scanVM: ScanViewModel
    @EnvironmentObject private var model: AppModel

    var body: some View {
        switch scanVM.phase {
        case .idle, .scanning:
            ScanProgressView(scanVM: scanVM)
        case .streaming(let partial, _):
            // Show partial results with an in-progress indicator (TDS-200, TASK-M2-010).
            if partial.isEmpty {
                ScanProgressView(scanVM: scanVM)
            } else if let reviewVM = makePreviewVM(for: partial) {
                GroupReviewView(reviewVM: reviewVM)
                    .overlay(alignment: .top) {
                        streamingBanner
                    }
            }
        case .cancelled:
            ContentUnavailableView("Scan cancelled", systemImage: "xmark.circle")
        case .partial(let result):
            // REQ-118, TDS-205: partial results preserved on cancel.
            if result.isEmpty {
                ContentUnavailableView("Scan cancelled", systemImage: "xmark.circle")
            } else if let reviewVM = makePreviewVM(for: result) {
                GroupReviewView(reviewVM: reviewVM)
                    .overlay(alignment: .top) {
                        partialBanner(groupCount: result.groups.count)
                    }
            }
        case .finished(let result):
            if result.isEmpty {
                ContentUnavailableView(
                    "All clean", systemImage: "checkmark.seal.fill",
                    description: Text("No duplicates or junk in this selection.")
                )
            } else if let reviewVM = scanVM.makeReviewViewModel() {
                GroupReviewView(reviewVM: reviewVM)
            }
        }
    }

    private func makePreviewVM(for partial: ScanResult) -> ReviewViewModel? {
        ReviewViewModel(scan: partial, library: model.library, store: model.store)
    }

    private var streamingBanner: some View {
        Text("Finding more groups…")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 8)
    }

    private func partialBanner(groupCount: Int) -> some View {
        Text("Partial results — \(groupCount) group(s) found before cancellation")
            .font(.caption2)
            .foregroundStyle(.orange)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 8)
    }
}
