import SwiftUI

/// Permission onboarding + denied/limited recovery states (issues 01 + 12).
struct PermissionView: View {
    enum State { case request, denied, limited }

    let state: State
    @EnvironmentObject private var libraryVM: LibraryViewModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "photo.stack")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text(title).font(.title.bold()).multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer()
            VStack(spacing: 12) {
                Button(action: primaryAction) {
                    Text(primaryTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("Your photos are analyzed entirely on your iPhone. Nothing is ever uploaded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
    }

    private var title: String {
        switch state {
        case .request: return "Reclaim your storage"
        case .denied: return "Photo access needed"
        case .limited: return "Full access needed"
        }
    }

    private var message: String {
        switch state {
        case .request:
            return "Reclaim finds duplicates, near-duplicates, screenshots, and large videos so you can free up space — all on-device."
        case .denied:
            return "Reclaim can't scan your library without photo access. Enable Photos access in Settings to get started."
        case .limited:
            return "You granted access to only some photos. Reclaim needs full library access to find duplicates and junk across your whole camera roll."
        }
    }

    private var primaryTitle: String {
        switch state {
        case .request: return "Grant Photo Access"
        case .denied, .limited: return "Open Settings"
        }
    }

    private func primaryAction() {
        switch state {
        case .request:
            Task { await libraryVM.requestAccess() }
        case .denied, .limited:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
    }
}
