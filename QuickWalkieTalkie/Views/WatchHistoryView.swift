import SwiftUI

struct WatchHistoryView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact

    var body: some View {
        List {
            if model.history.isEmpty {
                Text("No walkies yet")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(model.history) { clip in
                Button {
                    Task { await model.playClip(clip) }
                } label: {
                    VStack(alignment: .leading) {
                        Text(clip.fromUserId == model.user?.id ? "You" : contact.displayName)
                        Text(clip.isPlayed ? "Played" : "Tap to play")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .navigationTitle("History")
        .task {
            model.selectContact(contact.id)
            await model.loadHistory()
        }
    }
}
