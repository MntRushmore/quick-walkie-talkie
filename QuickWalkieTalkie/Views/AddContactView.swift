import SwiftUI

struct AddContactView: View {
    @EnvironmentObject private var model: AppModel
    @State private var contacts: [WatchContact] = []
    @State private var typed = ""
    @State private var showKeypad = false
    @State private var permissionDenied = false

    var body: some View {
        List {
            Button("Type number") {
                showKeypad = true
            }
            if permissionDenied {
                Text("Contacts access is off. You can still type a number.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(contacts) { contact in
                Button {
                    Task { _ = await model.sendInvite(phone: contact.phone, contactName: contact.name) }
                } label: {
                    VStack(alignment: .leading) {
                        Text(contact.name)
                        Text(PhoneNumber.pretty(contact.phone))
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .navigationTitle("Add")
        .navigationDestination(isPresented: $showKeypad) {
            PhoneKeypadView(title: "Invite", value: $typed, confirmTitle: "Invite") {
                Task {
                    if await model.sendInvite(phone: typed) {
                        showKeypad = false
                    }
                }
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
}
