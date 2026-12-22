import SwiftUI

struct TalkView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact
    @State private var holding = false

    var body: some View {
        VStack(spacing: 8) {
            Text(contact.displayName)
                .font(.headline)
                .lineLimit(1)
            Text(statusText)
                .font(.caption2)
                .foregroundStyle(holding ? Theme.accent : Theme.muted)

            waveform

            ZStack {
                Circle()
                    .fill(holding ? Theme.accent : Theme.card)
                    .frame(width: 108, height: 108)
                VStack(spacing: 2) {
                    Image(systemName: holding ? "waveform" : "mic.fill")
                        .font(.title3.weight(.bold))
                    Text(holding ? "LIVE" : "HOLD")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(holding ? .black : .white)
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !holding else { return }
                        holding = true
                        Task { await model.startTalk(to: contact) }
                    }
                    .onEnded { _ in
                        holding = false
                        Task { await model.finishTalk(to: contact) }
                    }
            )

            NavigationLink("History", value: AppRoute.history(contact))
                .font(.caption2)
            HStack {
                Button(contact.muted ? "Unmute" : "Mute") {
                    Task { await model.setMuted(contact, muted: !contact.muted) }
                }
                Button("Remove") { Task { await model.remove(contact) } }
                Button("Block") { Task { await model.block(contact) } }
                    .tint(Theme.danger)
            }
            .font(.caption2)
        }
        .navigationTitle("Talk")
        .onAppear { model.selectContact(contact.id) }
    }

    private var statusText: String {
        if let incoming = model.incomingFrom { return "\(incoming) talking" }
        if model.audio.isPlaying { return "Playing" }
        if holding { return "Release to send" }
        if let status = model.lastSendStatus { return status }
        if !model.isRealtimeConnected { return "Connecting…" }
        return contact.online ? "Online" : "Offline · clip if needed"
    }

    private var waveform: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(model.audio.levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 10 + level * 22)
            }
        }
        .frame(height: 34)
        .opacity(holding || model.audio.isPlaying ? 1 : 0.35)
    }
}
