import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var displayName = ""
    @State private var confirmDelete = false
    @State private var showLinkPhone = false

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    TextField("Display name", text: $displayName)
                    Button("Save name") {
                        Task { _ = await model.updateDisplayName(displayName) }
                    }
                    if let phone = model.user?.phone {
                        LabeledContent("Phone", value: PhoneNumber.pretty(phone))
                    } else {
                        Button("Link phone number") { showLinkPhone = true }
                    }
                }
                Section("People") {
                    NavigationLink { ContactsManageView() } label: { Label("Contacts", systemImage: "person.2.fill") }
                    NavigationLink { InvitesView() } label: { Label("Invites", systemImage: "envelope.fill") }
                    NavigationLink { BlockedView() } label: { Label("Blocked", systemImage: "hand.raised.fill") }
                }
                Section("Walkie") {
                    Toggle("Sounds", isOn: Binding(
                        get: { AppSettings.soundEnabled },
                        set: { AppSettings.soundEnabled = $0 }
                    ))
                    Toggle("Haptics", isOn: Binding(
                        get: { AppSettings.hapticsEnabled },
                        set: { AppSettings.hapticsEnabled = $0 }
                    ))
                    Button {
                        model.showOnboarding = true
                    } label: {
                        Label("Show tips again", systemImage: "lightbulb.fill")
                    }
                }
                Section {
                    Button("Sign Out") {
                        Task {
                            await model.signOut()
                            dismiss()
                        }
                    }
                    Button("Delete Account", role: .destructive) {
                        confirmDelete = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { displayName = model.user?.displayName ?? "" }
            .sheet(isPresented: $showLinkPhone) {
                LinkPhoneView()
            }
            .tint(Theme.accent)
            .confirmationDialog("Delete account?", isPresented: $confirmDelete) {
                Button("Delete Account", role: .destructive) {
                    Task {
                        await model.deleteAccount()
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct LinkPhoneView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var code = ""
    @State private var normalized = ""
    @State private var awaitingCode = false
    @State private var firebaseVerificationID: String?

    var body: some View {
        NavigationStack {
            Form {
                if awaitingCode {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                    Button("Verify") {
                        Task { await verify() }
                    }
                } else {
                    TextField("Phone number", text: $phone)
                        .keyboardType(.phonePad)
                    Button("Send code") {
                        Task { await request() }
                    }
                }
            }
            .navigationTitle("Link Phone")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func request() async {
        guard let e164 = PhoneNumber.toE164(phone) else {
            model.errorMessage = "Enter a valid phone number."
            return
        }
        do {
            normalized = e164
            if FirebasePhoneAuth.isAvailable {
                firebaseVerificationID = try await FirebasePhoneAuth.sendCode(to: e164)
            } else {
                firebaseVerificationID = nil
                let response = try await model.api.requestLinkPhone(phone: e164)
                normalized = response.phone
            }
            awaitingCode = true
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func verify() async {
        do {
            if let verificationID = firebaseVerificationID {
                let idToken = try await FirebasePhoneAuth.confirmCode(verificationID: verificationID, code: code.filter(\.isNumber))
                model.user = try await model.api.linkPhoneFirebase(idToken: idToken)
            } else {
                model.user = try await model.api.verifyLinkPhone(phone: normalized, code: code.filter(\.isNumber))
            }
            await model.refreshAll()
            dismiss()
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}

struct ContactsManageView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            ForEach(model.contacts) { contact in
                NavigationLink {
                    ContactDetailView(contact: contact)
                } label: {
                    HStack {
                        Circle()
                            .fill(contact.online ? Theme.accent : Theme.muted)
                            .frame(width: 8, height: 8)
                        Text(contact.displayName)
                        Spacer()
                        if contact.unreadCount > 0 {
                            Text("\(contact.unreadCount)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .background(Theme.warning, in: Capsule())
                        }
                    }
                }
                .swipeActions {
                    Button("Block", role: .destructive) { Task { await model.block(contact) } }
                    Button("Remove") { Task { await model.remove(contact) } }
                }
            }
            if model.contacts.isEmpty {
                Text("No contacts yet. Invite someone with +.")
                    .foregroundStyle(Theme.muted)
            }
        }
        .navigationTitle("Contacts")
        .task { await model.refreshAll() }
    }
}

struct InvitesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            if model.incomingInvites.isEmpty && model.outgoingInvites.isEmpty {
                Text("No pending invites").foregroundStyle(Theme.muted)
            }
            if !model.incomingInvites.isEmpty {
                Section("Incoming") {
                    ForEach(model.incomingInvites) { invite in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(invite.from?.displayName ?? invite.phone).font(.headline)
                            HStack {
                                Button("Accept") { Task { await model.accept(invite) } }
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
                                .font(.caption)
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
                Text("No blocked contacts").foregroundStyle(Theme.muted)
            }
            ForEach(model.blocked) { person in
                HStack {
                    VStack(alignment: .leading) {
                        Text(person.displayName)
                        if let phone = person.phone {
                            Text(PhoneNumber.pretty(phone))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer()
                    Button("Unblock") { Task { await model.unblock(person) } }
                }
            }
        }
        .navigationTitle("Blocked")
        .task { await model.loadBlocks() }
    }
}

struct ContactDetailView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact
    @State private var nickname = ""

    var body: some View {
        List {
            Section("Nickname") {
                TextField("Nickname", text: $nickname)
                Button("Save nickname") {
                    Task { await model.setNickname(contact, nickname: nickname) }
                }
            }
            Section {
                Toggle("Mute notifications", isOn: Binding(
                    get: { model.contacts.first(where: { $0.id == contact.id })?.muted ?? contact.muted },
                    set: { value in Task { await model.setMuted(contact, muted: value) } }
                ))
                Button(contact.favorite ? "Favorite" : "Make favorite") {
                    Task { await model.setFavorite(contact) }
                }
                NavigationLink("Message history") {
                    HistoryView(contact: contact)
                }
            }
        }
        .navigationTitle(contact.displayName)
        .onAppear { nickname = contact.nickname ?? "" }
    }
}
