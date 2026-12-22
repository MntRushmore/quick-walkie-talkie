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
                    Button("Send invite") {
                        Task {
                            if await model.sendInvite(phone: typed) {
                                typed = ""
                            }
                        }
                    }
                    .disabled(model.isBusy)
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
                            VStack(alignment: .leading, spacing: 4) {
                                Text(contact.name).foregroundStyle(.white)
                                Text(PhoneNumber.pretty(contact.phone))
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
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
