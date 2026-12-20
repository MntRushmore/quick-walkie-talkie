import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var crown = 0.0

    var body: some View {
        List {
            if let clip = model.pendingClipToPlay ?? model.inbox.first {
                Button {
                    Task { await model.playClip(clip) }
                } label: {
                    Label("Play walkie", systemImage: "play.circle.fill")
                }
                .tint(Theme.accent)
            }

            if !model.incomingInvites.isEmpty {
                Section("Invites") {
                    ForEach(model.incomingInvites) { invite in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(invite.from?.displayName ?? invite.phone)
                                .font(.headline)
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

            if let incoming = model.incomingFrom {
                Text("\(incoming) is talking")
                    .foregroundStyle(Theme.accent)
            }

            Section("Talk") {
                NavigationLink(value: AppRoute.talk(.echo)) {
                    contactRow(.echo)
                }
                ForEach(model.contacts) { contact in
                    NavigationLink(value: AppRoute.talk(contact)) {
                        contactRow(contact)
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
            }

            Section {
                NavigationLink(value: AppRoute.add) {
                    Label("Add", systemImage: "plus")
                }
                NavigationLink(value: AppRoute.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .navigationTitle("Quick Walkie Talkie")
        .focusable()
        .digitalCrownRotation($crown)
        .task { await model.refreshAll() }
        .refreshable { await model.refreshAll() }
    }

    private func contactRow(_ contact: Contact) -> some View {
        HStack {
            Circle()
                .fill(contact.online ? Theme.accent : Theme.muted)
                .frame(width: 8, height: 8)
            Text(contact.displayName)
            Spacer()
        }
    }
}
