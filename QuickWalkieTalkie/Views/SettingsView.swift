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
            NavigationLink(value: AppRoute.contacts) {
                Text("Contacts")
            }
            NavigationLink(value: AppRoute.invites) {
                Text("Invites")
            }
            NavigationLink(value: AppRoute.blocked) {
                Text("Blocked")
            }
            Toggle("Sounds", isOn: Binding(
                get: { AppSettings.soundEnabled },
                set: { AppSettings.soundEnabled = $0 }
            ))
            Toggle("Haptics", isOn: Binding(
                get: { AppSettings.hapticsEnabled },
                set: { AppSettings.hapticsEnabled = $0 }
            ))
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

struct ContactsManageView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            ForEach(model.contacts) { contact in
                Button {
                    model.selectContact(contact.id)
                    model.showTalkScreen()
                } label: {
                    contactLabel(contact)
                }
                .swipeActions {
                    Button("Block", role: .destructive) {
                        Task { await model.block(contact) }
                    }
                    Button("Remove") {
                        Task { await model.remove(contact) }
                    }
                }
            }
            if model.contacts.isEmpty {
                Text("No contacts yet. Use + to invite someone.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
        }
        .navigationTitle("Contacts")
        .task { await model.refreshAll() }
    }

    private func contactLabel(_ contact: Contact) -> some View {
        HStack {
            Circle()
                .fill(contact.online ? Theme.accent : Theme.muted)
                .frame(width: 8, height: 8)
            Text(contact.displayName)
            Spacer()
            if contact.id == model.selectedContactID {
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.accent)
            }
        }
    }
}

struct InvitesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            if model.incomingInvites.isEmpty && model.outgoingInvites.isEmpty {
                Text("No pending invites")
                    .foregroundStyle(Theme.muted)
            }
            if !model.incomingInvites.isEmpty {
                Section("Incoming") {
                    ForEach(model.incomingInvites) { invite in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(invite.from?.displayName ?? invite.phone)
                                .font(.headline)
                            HStack {
                                Button("Accept") {
                                    Task {
                                        await model.accept(invite)
                                        model.showTalkScreen()
                                    }
                                }
                                    .tint(Theme.accent)
                                Button("Decline") { Task { await model.decline(invite) } }
                                    .tint(Theme.danger)
                            }
                        }
                    }
                }
            }
            if !model.outgoingInvites.isEmpty {
                Section("Sent") {
                    ForEach(model.outgoingInvites) { invite in
                        VStack(alignment: .leading) {
                            Text(invite.to?.displayName ?? invite.phone)
                            Text("Waiting for Accept")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
        .navigationTitle("Invites")
        .task { await model.refreshAll() }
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
