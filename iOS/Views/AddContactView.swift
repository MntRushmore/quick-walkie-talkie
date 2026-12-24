import SwiftUI

struct AddContactView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var contacts: [PhoneContact] = []
    @State private var typed = ""
    @State private var permissionDenied = false
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Invite by number") {
                    TextField("Phone number", text: $typed)
                        .keyboardType(.phonePad)
                    Button {
                        Task {
                            if await model.sendInvite(phone: typed) {
                                typed = ""
                            }
                        }
                    } label: {
                        Label("Send invite", systemImage: "paperplane.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(typed.isEmpty ? Theme.muted : Theme.accent)
                    }
                    .disabled(model.isBusy || typed.isEmpty)
                    Text("They must Accept before you can talk. After sending, Messages opens so you can text them the App Store link.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Section("From Contacts") {
                    if permissionDenied {
                        Text("Contacts access is off. You can still type a number.")
                            .foregroundStyle(Theme.muted)
                    }
                    ForEach(filtered) { contact in
                        Button {
                            Task { _ = await model.sendInvite(phone: contact.phone, contactName: contact.name) }
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(Theme.accent.opacity(0.18))
                                    .frame(width: 36, height: 36)
                                    .overlay(
                                        Text(String(contact.name.prefix(1)).uppercased())
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(Theme.accent)
                                    )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(contact.name).foregroundStyle(.white)
                                    Text(PhoneNumber.pretty(contact.phone))
                                        .font(.caption)
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Image(systemName: "person.crop.circle.badge.plus")
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .disabled(model.isBusy)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Invite")
            .searchable(text: $query, prompt: "Search contacts")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                let granted = await ContactsService.requestAccess()
                permissionDenied = !granted
                if granted {
                    contacts = ContactsService.loadPhoneContacts()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var filtered: [PhoneContact] {
        guard !query.isEmpty else { return contacts }
        return contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.phone.contains(query.filter(\.isNumber))
        }
    }
}
