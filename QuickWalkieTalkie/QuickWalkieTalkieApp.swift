import SwiftUI

@main
struct QuickWalkieTalkieApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .onAppear {
                    AppDelegate.model = model
                }
        }
    }
}
