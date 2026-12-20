import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.isSignedIn {
                NavigationStack {
                    HomeView()
                        .navigationDestination(for: AppRoute.self) { route in
                            switch route {
                            case .talk(let contact):
                                TalkView(contact: contact)
                            case .add:
                                AddContactView()
                            case .settings:
                                SettingsView()
                            case .linkPhone:
                                PhoneAuthView(mode: .link)
                            case .blocked:
                                BlockedView()
                            }
                        }
                }
            } else {
                AuthView()
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .alert("Quick Walkie Talkie", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
