import SwiftUI

/// Cancellable scan progress (issue 02).
/// During the streaming phase (`ScanViewModel.Phase.streaming`), also shows
/// how many groups have been found so far (TDS-200, TASK-M2-010).
struct ScanProgressView: View {
    @ObservedObject var scanVM: ScanViewModel

    private var fraction: Double {
        switch scanVM.phase {
        case .scanning(let f): return f
        case .streaming(_, let f): return f
        default: return 0
        }
    }

    /// Number of groups found so far during the streaming phase.
    private var partialGroupCount: Int {
        if case .streaming(let partial, _) = scanVM.phase {
            return partial.groups.count
        }
        return 0
    }

    private var isStreaming: Bool {
        if case .streaming = scanVM.phase { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 20) {
            ProgressView(value: fraction) {
                Text(isStreaming ? "Finding duplicates & junk" : "Scanning for duplicates & junk")
            } currentValueLabel: {
                Text("\(Int(fraction * 100))%").monospacedDigit()
            }
            .progressViewStyle(.linear)
            .padding(.horizontal, 40)

            // Show partial group count during streaming (TDS-200).
            if isStreaming && partialGroupCount > 0 {
                Text("\(partialGroupCount) group\(partialGroupCount == 1 ? "" : "s") found so far")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("Everything is analyzed on your device.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Cancel", role: .cancel) { scanVM.cancel() }
                .buttonStyle(.bordered)
        }
        .padding()
    }
}
