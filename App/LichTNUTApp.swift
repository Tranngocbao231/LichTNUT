import SwiftUI
import UserNotifications

@main
struct LichTNUTApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = AppModel.shared

    init() {
        UNUserNotificationCenter.current().delegate = ForegroundNotifications.shared
    }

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
            .background { ThemeHost() }
            #if DEBUG
            .task { await Demo.run() }
            .overlay { if Demo.widgetPage > 0 { WidgetGallery(page: Demo.widgetPage) } }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await AppModel.shared.didBecomeActive() }
            case .background: AppModel.shared.didEnterBackground()
            default: break
            }
        }
        .backgroundTask(.appRefresh(AppModel.refreshTaskID)) {
            await AppModel.shared.refreshInBackground()
        }
    }
}
