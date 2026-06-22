import SwiftUI

/// Routes by authorization state (issue 01) and surfaces the share-extension
/// scoped scan when a selection was handed off (issue 11).
struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var libraryVM: LibraryViewModel

    var body: some View {
        Group {
            switch libraryVM.authStatus {
            case .authorized, .limited:
                BucketBrowserView()
            case .notDetermined:
                PermissionView(state: .request)
            case .denied, .restricted:
                PermissionView(state: .denied)
            }
        }
        .task {
            if libraryVM.authStatus == .authorized || libraryVM.authStatus == .limited {
                await libraryVM.refresh()
            }
        }
        .sheet(isPresented: sharedSelectionBinding) {
            SharedScanFlowView()
                .environmentObject(model)
                .environmentObject(libraryVM)
                .environmentObject(model.store)
        }
    }

    private var sharedSelectionBinding: Binding<Bool> {
        Binding(
            get: { model.pendingSharedAssetIDs != nil },
            set: { if !$0 { model.pendingSharedAssetIDs = nil } }
        )
    }
}
