import SwiftUI

@main
struct LocalHubApp: App {
    @StateObject private var model = HubModel.shared

    init() {
        BackgroundRefreshManager.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .task { model.bootstrap() }
        }
    }
}
