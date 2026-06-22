import SwiftUI

/// Drives scan → review for a selected bucket (issues 02–04).
struct ScanFlowView: View {
    let bucket: PhotoBucket
    @EnvironmentObject private var libraryVM: LibraryViewModel
    @EnvironmentObject private var store: Store
    @StateObject private var scanVM: ScanViewModelHolder = ScanViewModelHolder()

    var body: some View {
        content
            .navigationTitle(bucket.title)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if scanVM.inner == nil {
                    let assets = libraryVM.assets(in: bucket)
                    let vm = libraryVM.makeScanViewModel(for: assets)
                    scanVM.set(vm)
                    vm.start()
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let vm = scanVM.inner {
            ScanFlowInner(scanVM: vm)
        } else {
            ProgressView()
        }
    }
}

/// Holds the scan VM so it survives view re-evaluation without re-scanning.
@MainActor
final class ScanViewModelHolder: ObservableObject {
    @Published private(set) var inner: ScanViewModel?
    func set(_ vm: ScanViewModel) { inner = vm }
}

private struct ScanFlowInner: View {
    @ObservedObject var scanVM: ScanViewModel
    @EnvironmentObject private var library: LibraryViewModel
    @EnvironmentObject private var store: Store

    var body: some View {
        switch scanVM.phase {
        case .idle, .scanning:
            ScanProgressView(scanVM: scanVM)
        case .streaming(let partial, _):
            // Progressive results: show finalized groups with an in-progress overlay.
            // TDS-200: visible in-progress indicator while more results are coming.
            streamingView(partial: partial)
        case .cancelled:
            ContentUnavailableView(
                "Scan cancelled", systemImage: "xmark.circle",
                description: Text("Pull back and tap the period again to rescan.")
            )
        case .finished(let result):
            if result.isEmpty {
                ContentUnavailableView(
                    "All clean here",
                    systemImage: "checkmark.seal.fill",
                    description: Text("No duplicates or junk found in this period.")
                )
            } else if let reviewVM = scanVM.makeReviewViewModel() {
                GroupReviewView(reviewVM: reviewVM)
            }
        }
    }

    /// Renders partial results during the streaming phase with a visible in-progress
    /// indicator (TDS-200). The user can begin reviewing while more groups are being found.
    @ViewBuilder
    private func streamingView(partial: ScanResult) -> some View {
        ZStack(alignment: .top) {
            if partial.isEmpty {
                // Still scanning, no groups yet — show the progress screen.
                ScanProgressView(scanVM: scanVM)
            } else {
                // Show partial results with a non-blocking progress banner.
                // A temporary ReviewViewModel is created for display only;
                // the final one is created when scan completes.
                let previewVM = previewReviewViewModel(for: partial)
                GroupReviewView(reviewVM: previewVM)
                    .overlay(alignment: .top) {
                        ScanProgressBanner(scanVM: scanVM)
                    }
            }
        }
    }

    /// Creates a non-stored ReviewViewModel for streaming preview display.
    /// This is replaced by the real one when scanning finishes.
    private func previewReviewViewModel(for partial: ScanResult) -> ReviewViewModel {
        ReviewViewModel(scan: partial, library: library.library, store: store)
    }
}

/// A compact top-banner shown during streaming to indicate scan is still running.
/// TDS-200: in-progress affordance with stable transition to completed state.
private struct ScanProgressBanner: View {
    @ObservedObject var scanVM: ScanViewModel

    private var fraction: Double {
        switch scanVM.phase {
        case .scanning(let f): return f
        case .streaming(_, let f): return f
        default: return 1.0
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(.blue)
            Text("Finding more groups... \(Int(fraction * 100))%")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }
}
