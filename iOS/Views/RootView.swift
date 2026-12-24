import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false
    @State private var showAdd = false

    var body: some View {
        Group {
            if model.isSignedIn {
                if model.showOnboarding {
                    OnboardingView()
                } else {
                    HomeView(showSettings: $showSettings, showAdd: $showAdd)
                        .sheet(isPresented: $showSettings) {
                            SettingsView()
                        }
                        .sheet(isPresented: $showAdd) {
                            AddContactView()
                        }
                }
            } else {
                AuthView()
            }
        }
        .background(AppBackground())
        #if DEBUG && targetEnvironment(simulator)
        .task {
            guard ScreenshotMode.isActive else { return }
            await ScreenshotMode.prepare(model)
            switch ScreenshotMode.screen {
            case "settings": showSettings = true
            case "invite": showAdd = true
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
            Text("Quick Walkie Talkie can notify you as soon as a friend sends a walkie-talkie message, even if the app is in the background.")
        }
        .sheet(item: $model.pendingInviteMessage) { draft in
            MessageComposeView(draft: draft) {
                model.pendingInviteMessage = nil
            }
        }
        .overlay(alignment: .top) {
            if let status = model.statusMessage {
                Text(status)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.card, in: Capsule())
                    .padding(.top, 12)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                            model.statusMessage = nil
                        }
                    }
            }
        }
        .onOpenURL { url in
            // reCAPTCHA fallback for Firebase phone verification returns through the app's URL scheme.
            if FirebasePhoneAuth.handleOpenURL(url) { return }
            if url.host == "talk", let id = url.pathComponents.dropFirst().first {
                model.selectContact(id)
            }
        }
    }
}
