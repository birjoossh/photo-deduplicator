import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var libraryVM: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false
    // TDS-208, REQ-126: junk detection toggle backed by AppSettings / UserDefaults.
    @State private var junkDetectionEnabled: Bool = AppSettings.junkDetectionEnabled

    var body: some View {
        NavigationStack {
            List {
                Section("Subscription") {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(store.entitlements.isPro ? "Pro" : "Free")
                            .foregroundStyle(store.entitlements.isPro ? .green : .secondary)
                    }
                    if !store.entitlements.isPro {
                        Text("Free deletes remaining: \(store.entitlements.freeDeletesRemaining)")
                            .foregroundStyle(.secondary)
                        Button("Unlock Reclaim Pro") { showPaywall = true }
                    }
                    Button("Restore Purchases") { Task { await store.restorePurchases() } }
                }

                Section("Photo Access") {
                    HStack {
                        Text("Access")
                        Spacer()
                        Text(accessLabel).foregroundStyle(.secondary)
                    }
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }

                Section {
                    Toggle(isOn: $junkDetectionEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Screenshot & Video Detection")
                            Text("Find screenshots and large videos for cleanup")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: junkDetectionEnabled) { _, newValue in
                        AppSettings.junkDetectionEnabled = newValue
                    }
                } header: {
                    Text("Detection")
                } footer: {
                    Text("When off, only duplicate photos are detected. Screenshots and large videos are not flagged. All analysis remains on-device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Label("All analysis happens on your device. No photo or analysis data ever leaves your iPhone.", systemImage: "lock.shield")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Privacy")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showPaywall) { PaywallView().environmentObject(store) }
        }
    }

    private var accessLabel: String {
        switch libraryVM.authStatus {
        case .authorized: return "Full"
        case .limited: return "Limited"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not set"
        }
    }
}
