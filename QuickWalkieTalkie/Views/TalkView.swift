import SwiftUI

struct TalkView: View {
    @EnvironmentObject private var model: AppModel
    let contact: Contact
    @State private var holding = false

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 190
            let buttonSize = max(48, min(compact ? 62 : 92, geo.size.width * 0.42, geo.size.height - (compact ? 104 : 120)))
            ScrollView {
                VStack(spacing: compact ? 4 : 6) {
                    Text(contact.displayName)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(statusText)
                        .font(.caption2)
                        .foregroundStyle(holding ? Theme.accent : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    if holding || model.audio.isPlaying {
                        waveform
                    }

                    holdButton(size: buttonSize)

                    HStack(spacing: 6) {
                        NavigationLink(value: AppRoute.history(contact)) {
                            Label("History", systemImage: "clock.arrow.circlepath")
                                .font(.caption2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .tint(Theme.accent)
                        Button {
                            Task { await model.setMuted(contact, muted: !contact.muted) }
                        } label: {
                            Image(systemName: contact.muted ? "bell" : "bell.slash")
                        }
                        .accessibilityLabel(contact.muted ? "Unmute" : "Mute")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    HStack(spacing: 6) {
                        Button("Remove") { Task { await model.remove(contact) } }
                        Button("Block") { Task { await model.block(contact) } }
                            .tint(Theme.danger)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .font(.caption2)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
                .padding(.bottom, 6)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .navigationTitle("Talk")
        .onAppear { model.selectContact(contact.id) }
    }

    private func holdButton(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(holding ? 0.7 : 0.25), lineWidth: holding ? 4 : 2)
                .frame(width: size + 8, height: size + 8)
            Circle()
                .fill(holding ? Theme.accent : Theme.card)
                .frame(width: size, height: size)
            VStack(spacing: 2) {
                Image(systemName: holding ? "waveform" : "mic.fill")
                    .font(.system(size: size * 0.26, weight: .bold))
                Text(holding ? "LIVE" : "HOLD")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(holding ? .black : .white)
        }
        .frame(width: size + 10, height: size + 10)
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
        .accessibilityLabel(holding ? "Release to send" : "Hold to talk")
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
                    .frame(width: 3, height: 6 + level * 14)
            }
        }
        .frame(height: 22)
    }
}
