import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmDelete = false

    var body: some View {
        List {
            if let user = model.user {
                Text(user.displayName)
                if let phone = user.phone {
                    Text(PhoneNumber.pretty(phone))
                        .foregroundStyle(Theme.muted)
                } else {
                    NavigationLink(value: AppRoute.linkPhone) {
                        Text("Link phone number")
                    }
                }
            }
            NavigationLink(value: AppRoute.blocked) {
                Text("Blocked")
            }
            Button("Sign Out") {
                Task { await model.signOut() }
            }
            Button("Delete Account", role: .destructive) {
                confirmDelete = true
            }
        }
        .navigationTitle("Settings")
        .confirmationDialog("Delete account?", isPresented: $confirmDelete) {
            Button("Delete Account", role: .destructive) {
                Task { await model.deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct BlockedView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            if model.blocked.isEmpty {
                Text("No blocked contacts")
                    .foregroundStyle(Theme.muted)
            }
            ForEach(model.blocked) { person in
                HStack {
                    VStack(alignment: .leading) {
                        Text(person.displayName)
                        if let phone = person.phone {
                            Text(PhoneNumber.pretty(phone))
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer()
                    Button("Unblock") {
                        Task { await model.unblock(person) }
                    }
                }
            }
        }
        .navigationTitle("Blocked")
        .task { await model.loadBlocks() }
    }
}
