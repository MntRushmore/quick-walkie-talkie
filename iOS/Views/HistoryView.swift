import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact

    var body: some View {
        List {
            if model.history.isEmpty {
                Text("No walkie messages yet.")
                    .foregroundStyle(Theme.muted)
            }
            ForEach(model.history) { clip in
                Button {
                    Task { await model.playClip(clip) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(clip.fromUserId == model.user?.id ? "You" : contact.displayName)
                                .foregroundStyle(.white)
                            Text(receipt(for: clip))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Text(duration(clip.durationMs))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                        Image(systemName: "play.circle.fill")
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(contact.displayName)
        .task {
            model.selectContact(contact.id)
            await model.loadHistory()
        }
    }

    private func receipt(for clip: VoiceClip) -> String {
        if clip.fromUserId == model.user?.id {
            if clip.isPlayed { return "Listened" }
            if clip.isDelivered { return "Delivered" }
            return "Sent"
        }
        return clip.isPlayed ? "Played" : "Missed · tap to play"
    }

    private func duration(_ ms: Int) -> String {
        let seconds = max(ms, 0) / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
