import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var holding = false
    @State private var crown = 0.0
    @State private var scrolledID: String?

    var body: some View {
        VStack(spacing: 4) {
            topBar
            if let invite = model.incomingInvites.first {
                invitePrompt(invite)
            } else if let clip = pendingClip {
                clipPrompt(clip)
            }
            if model.carouselContacts.isEmpty {
                Text("Invite someone with +")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            } else {
                carousel
                identity
                holdButton
                statusLine
            }
        }
        .padding(.horizontal, 2)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarHidden(true)
        .focusable(!holding)
        .digitalCrownRotation(
            $crown,
            from: 0,
            through: max(Double(model.carouselContacts.count - 1), 0),
            by: 1,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onChange(of: crown) { _, newValue in
            selectIndex(Int(newValue.rounded()), haptic: false)
        }
        .onChange(of: model.selectedContactID) { _, id in
            syncCrown(to: id)
            scrolledID = id
        }
        .onChange(of: model.carouselContacts.map(\.id)) { _, _ in
            model.syncSelection()
            syncCrown(to: model.selectedContactID)
            scrolledID = model.selectedContactID
        }
        .task {
            await model.refreshAll()
            scrolledID = model.selectedContactID
            syncCrown(to: model.selectedContactID)
        }
    }

    private var topBar: some View {
        HStack {
            NavigationLink(value: AppRoute.add) {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
            Spacer()
            if model.incomingInvites.count > 1 {
                NavigationLink(value: AppRoute.invites) {
                    Text("\(model.incomingInvites.count)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(width: 22, height: 22)
                        .background(Theme.warning, in: Circle())
                }
                .buttonStyle(.plain)
            }
            NavigationLink(value: AppRoute.settings) {
                Image(systemName: "gearshape")
                    .font(.caption.weight(.semibold))
                    .frame(width: 26, height: 26)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var carousel: some View {
        GeometryReader { geo in
            let selectedSize: CGFloat = 46
            let sidePad = max((geo.size.width - selectedSize) / 2, 18)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.carouselContacts) { contact in
                        avatar(contact)
                            .id(contact.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, sidePad)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $scrolledID, anchor: .center)
            .onChange(of: scrolledID) { _, id in
                guard let id, id != model.selectedContactID else { return }
                model.selectContact(id)
                Haptics.detent()
            }
        }
        .frame(height: 54)
    }

    private func avatar(_ contact: Contact) -> some View {
        let selected = contact.id == model.selectedContactID
        return Button {
            model.selectContact(contact.id)
            scrolledID = contact.id
            Haptics.click()
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(selected ? Theme.accent.opacity(0.22) : Theme.card)
                    .overlay(
                        Circle()
                            .stroke(selected ? Theme.accent : Color.white.opacity(0.14), lineWidth: selected ? 3 : 1)
                    )
                    .frame(width: selected ? 46 : 32, height: selected ? 46 : 32)
                    .overlay(
                        Text(initials(for: contact))
                            .font(selected ? .headline : .caption2)
                            .foregroundStyle(selected ? Color.white : Theme.muted)
                    )
                if contact.unreadCount > 0 {
                    Circle()
                        .fill(Theme.warning)
                        .frame(width: 8, height: 8)
                        .offset(x: 2, y: -18)
                }
                if selected {
                    Circle()
                        .fill(contact.online ? Theme.accent : Theme.muted)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Theme.background, lineWidth: 1.5))
                        .offset(x: 1, y: 1)
                }
            }
            .opacity(selected ? 1 : 0.5)
            .frame(width: 48, height: 50)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contact.displayName)
    }

    private var identity: some View {
        VStack(spacing: 1) {
            Text(model.selectedContact?.displayName ?? "Walkie")
                .font(.headline)
                .lineLimit(1)
            Text(presenceText)
                .font(.caption2)
                .foregroundStyle(holding ? Theme.accent : Theme.muted)
                .lineLimit(1)
        }
    }

    private var holdButton: some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(holding ? 0.7 : 0.22), lineWidth: holding ? 4 : 2)
                .frame(width: 96, height: 96)
            Circle()
                .fill(holding ? Theme.accent : Theme.card)
                .frame(width: 82, height: 82)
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
                    guard !holding, let contact = model.selectedContact else { return }
                    holding = true
                    Task { await model.startTalk(to: contact) }
                }
                .onEnded { _ in
                    holding = false
                    guard let contact = model.selectedContact else { return }
                    Task { await model.finishTalk(to: contact) }
                }
        )
        .accessibilityLabel(holding ? "Release to send" : "Hold to talk")
    }

    private var statusLine: some View {
        Group {
            if holding || model.audio.isPlaying {
                waveform
            } else if let incoming = model.incomingFrom {
                Text("\(incoming) is talking")
                    .foregroundStyle(Theme.accent)
            } else if let status = model.lastSendStatus {
                Text(status)
                    .foregroundStyle(Theme.muted)
            } else {
                Text(connectionText)
                    .foregroundStyle(Theme.muted)
            }
        }
        .font(.caption2)
        .frame(height: 18)
    }

    private var waveform: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(model.audio.levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 3, height: 6 + level * 12)
            }
        }
    }

    private func invitePrompt(_ invite: Invite) -> some View {
        VStack(spacing: 4) {
            Text("\(invite.from?.displayName ?? invite.phone) invited you")
                .font(.caption2)
                .lineLimit(1)
            HStack {
                Button("Accept") { Task { await model.accept(invite) } }
                    .tint(Theme.accent)
                Button("Decline") { Task { await model.decline(invite) } }
                    .tint(Theme.danger)
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
    }

    private func clipPrompt(_ clip: VoiceClip) -> some View {
        Button {
            Task { await model.playClip(clip) }
        } label: {
            Label("Play walkie", systemImage: "play.circle.fill")
                .font(.caption2)
        }
        .tint(Theme.accent)
    }

    private var pendingClip: VoiceClip? {
        if let pending = model.pendingClipToPlay { return pending }
        if let match = model.inbox.first(where: { $0.fromUserId == model.selectedContactID }) {
            return match
        }
        return model.inbox.first
    }

    private var presenceText: String {
        if holding { return "Release to send" }
        return model.selectedContact?.online == true ? "Online" : "Offline"
    }

    private var connectionText: String {
        if !model.isRealtimeConnected { return "Connecting…" }
        if !model.inbox.isEmpty { return "Missed walkie" }
        return "Live"
    }

    private func selectIndex(_ index: Int, haptic: Bool) {
        guard model.carouselContacts.indices.contains(index) else { return }
        let id = model.carouselContacts[index].id
        guard id != model.selectedContactID else { return }
        model.selectContact(id)
        scrolledID = id
        if haptic { Haptics.detent() }
    }

    private func syncCrown(to id: String) {
        if let index = model.carouselContacts.firstIndex(where: { $0.id == id }) {
            crown = Double(index)
        }
    }

    private func initials(for contact: Contact) -> String {
        let letters = contact.displayName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}
