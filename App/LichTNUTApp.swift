import SwiftUI

@main
struct LichTNUTApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if model.isSignedIn {
                    MainView()
                } else {
                    LoginView()
                }
            }
            .environment(model)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await AppModel.shared.refreshIfStale() }
            case .background: AppModel.shared.scheduleBackgroundRefresh()
            default: break
            }
        }
        .backgroundTask(.appRefresh(AppModel.refreshTaskID)) {
            await AppModel.shared.scheduleBackgroundRefresh()
            await AppModel.shared.refresh()
        }
    }
}
