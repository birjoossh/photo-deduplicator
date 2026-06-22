import SwiftUI

@main
struct ReclaimApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.libraryVM)
                .environmentObject(model.store)
                .onOpenURL { model.handleURL($0) }
                .task { model.consumePendingSelection() }
        }
    }
}
