import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var path = NavigationPath()

    var body: some View {
        Group {
            if model.isSignedIn {
                NavigationStack(path: $path) {
                    HomeView()
                        .navigationDestination(for: AppRoute.self) { route in
                            Group {
                                switch route {
                                case .talk(let contact):
                                    TalkView(contact: contact)
                                case .add:
                                    AddContactView()
                                case .settings:
                                    SettingsView()
                                case .contacts:
                                    ContactsManageView()
                                case .invites:
                                    InvitesView()
                                case .linkPhone:
                                    PhoneAuthView(mode: .link)
                                case .blocked:
                                    BlockedView()
                                case .history(let contact):
                                    WatchHistoryView(contact: contact)
                                }
                            }
                            .navigationBarHidden(false)
                        }
                }
                .onChange(of: model.talkScreenEpoch) { _, _ in
                    path = NavigationPath()
                }
            } else {
                AuthView()
            }
        }
        .background(Theme.background.ignoresSafeArea())
        #if DEBUG && targetEnvironment(simulator)
        .task {
            guard ScreenshotMode.isActive else { return }
            await ScreenshotMode.prepare(model)
            path = NavigationPath()
            switch ScreenshotMode.screen {
            case "settings": path.append(AppRoute.settings)
            case "invite": path.append(AppRoute.add)
            case "contacts":
                path.append(AppRoute.settings)
                path.append(AppRoute.contacts)
            case "talk":
                if let c = model.selectedContact { path.append(AppRoute.talk(c)) }
            case "phone": path.append(AppRoute.linkPhone)
            default: break
            }
        }
        #endif
        .alert("Quick Walkie Talkie", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert("Turn on notifications?", isPresented: $model.needsNotificationPrompt) {
            Button("Allow") { model.confirmNotificationPermission() }
            Button("Not now", role: .cancel) { model.needsNotificationPrompt = false }
        } message: {
            Text("Get a notification as soon as a friend sends a walkie-talkie message.")
        }
    }
}
