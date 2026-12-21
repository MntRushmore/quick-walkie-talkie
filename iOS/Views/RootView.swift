import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false
    @State private var showAdd = false

    var body: some View {
        Group {
            if model.isSignedIn {
                HomeView(showSettings: $showSettings, showAdd: $showAdd)
                    .sheet(isPresented: $showSettings) {
                        SettingsView()
                    }
                    .sheet(isPresented: $showAdd) {
                        AddContactView()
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
    }
}
