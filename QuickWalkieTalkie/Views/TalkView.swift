import SwiftUI

struct TalkView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact
    @State private var holding = false
    @State private var pulse = false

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
                    .scaleEffect(holding && pulse ? 1.06 : 1)
                    .shadow(color: holding ? Theme.accent.opacity(0.7) : .clear, radius: holding ? 10 : 0)
                VStack(spacing: 2) {
                    Image(systemName: holding ? "waveform" : "mic.fill")
                        .font(.title3.weight(.bold))
                    Text(holding ? "LIVE" : "HOLD")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(holding ? .black : .white)
            }
            .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: pulse)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !holding else { return }
                        holding = true
                        pulse = true
                        Task { await model.startTalk(to: contact) }
                    }
                    .onEnded { _ in
                        holding = false
                        pulse = false
                        Task { await model.finishTalk(to: contact) }
                    }
            )

            if contact.id != Contact.echo.id {
                HStack {
                    Button("Remove") { Task { await model.remove(contact) } }
                    Button("Block") { Task { await model.block(contact) } }
                        .tint(Theme.danger)
                }
                .font(.caption2)
            }
        }
        .navigationTitle(contact.id == Contact.echo.id ? "Echo" : "Talk")
        .onAppear { model.selectContact(contact.id) }
    }

    private var statusText: String {
        if let incoming = model.incomingFrom { return "\(incoming) talking" }
        if model.audio.isPlaying { return "Playing" }
        if holding { return "Release to send" }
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
