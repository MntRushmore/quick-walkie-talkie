import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var showSettings: Bool
    @Binding var showAdd: Bool
    @State private var holding = false
    @State private var scrolledID: String?
    @State private var showHistory = false

    var body: some View {
        GeometryReader { geo in
            let pad = geo.size.width >= 700
            VStack(spacing: pad ? 22 : 16) {
                topBar
                if pad {
                    iPadLayout
                } else {
                    phoneLayout
                }
            }
            .padding(.horizontal, pad ? 36 : 18)
            .padding(.vertical, 12)
            .frame(maxWidth: pad ? 980 : .infinity, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background.ignoresSafeArea())
        .task {
            await model.refreshAll()
            scrolledID = model.selectedContactID
            await model.loadHistory()
        }
        .onChange(of: model.selectedContactID) { _, id in
            scrolledID = id
        }
        .sheet(isPresented: $showHistory) {
            if let contact = model.selectedContact {
                NavigationStack { HistoryView(contact: contact) }
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                showAdd = true
                Haptics.click()
            } label: {
                Image(systemName: "plus")
                    .font(.headline.weight(.bold))
                    .frame(width: 42, height: 42)
                    .background(Theme.card, in: Circle())
            }
            Spacer()
            VStack(spacing: 2) {
                Text("Quick Walkie Talkie")
                    .font(.headline)
                Text(connectionLabel)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button {
                showSettings = true
                Haptics.click()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.headline)
                    .frame(width: 42, height: 42)
                    .background(Theme.card, in: Circle())
            }
        }
        .foregroundStyle(.white)
    }

    private var phoneLayout: some View {
        VStack(spacing: 18) {
            inviteOrClip
            if model.carouselContacts.isEmpty {
                emptyState
            } else {
                carousel(avatarSize: 72)
                identity
                Spacer(minLength: 8)
                holdButton(size: 168)
                statusLine
            }
            Spacer(minLength: 8)
        }
    }

    private var iPadLayout: some View {
        HStack(alignment: .center, spacing: 28) {
            VStack(alignment: .leading, spacing: 16) {
                inviteOrClip
                Text("Recent")
                    .font(.headline)
                    .foregroundStyle(Theme.muted)
                if model.carouselContacts.isEmpty {
                    emptyState
                } else {
                    contactGrid
                }
            }
            .frame(maxWidth: 420)
            .padding(22)
            .background(Theme.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 28))

            VStack(spacing: 18) {
                if model.selectedContact != nil {
                    identity
                    holdButton(size: 220)
                    statusLine
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity)
            .padding(28)
            .background(Theme.card.opacity(0.55), in: RoundedRectangle(cornerRadius: 32))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("No contacts yet")
                .font(.headline)
            Text("Tap + to invite someone from Contacts. They must Accept before you can talk.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(20)
    }

    @ViewBuilder
    private var inviteOrClip: some View {
        if let invite = model.incomingInvites.first {
            inviteCard(invite)
        } else if let clip = pendingClip {
            Button {
                Task { await model.playClip(clip) }
            } label: {
                Label(clip.fromUserId == model.selectedContactID ? "Play missed walkie" : "Play walkie", systemImage: "play.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 18))
            }
            .tint(Theme.accent)
        }
    }

    private func inviteCard(_ invite: Invite) -> some View {
        VStack(spacing: 10) {
            Text("\(invite.from?.displayName ?? invite.phone) invited you")
                .font(.headline)
            HStack(spacing: 12) {
                Button("Accept") { Task { await model.accept(invite) } }
                    .buttonStyle(AccentButtonStyle())
                Button("Decline") { Task { await model.decline(invite) } }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.danger.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
    }

    private func carousel(avatarSize: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(model.carouselContacts) { contact in
                    avatar(contact, size: contact.id == model.selectedContactID ? avatarSize : avatarSize * 0.78)
                        .id(contact.id)
                }
            }
            .padding(.horizontal, 8)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $scrolledID, anchor: .center)
        .onChange(of: scrolledID) { _, id in
            guard let id, id != model.selectedContactID else { return }
            model.selectContact(id)
            Haptics.detent()
        }
        .frame(height: avatarSize + 28)
    }

    private var contactGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 14)], spacing: 14) {
            ForEach(model.carouselContacts) { contact in
                Button {
                    model.selectContact(contact.id)
                    Haptics.click()
                } label: {
                    VStack(spacing: 8) {
                        avatar(contact, size: 68)
                        Text(contact.displayName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func avatar(_ contact: Contact, size: CGFloat) -> some View {
        let selected = contact.id == model.selectedContactID
        return Button {
            model.selectContact(contact.id)
            scrolledID = contact.id
            Haptics.click()
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(selected ? Theme.accent.opacity(0.22) : Theme.card)
                    .overlay(Circle().stroke(selected ? Theme.accent : Color.white.opacity(0.12), lineWidth: selected ? 3 : 1))
                    .frame(width: size, height: size)
                    .overlay(
                        Text(initials(for: contact))
                            .font(selected ? .title2.weight(.bold) : .headline)
                            .foregroundStyle(selected ? .white : Theme.muted)
                    )
                if contact.unreadCount > 0 {
                    Text("\(min(contact.unreadCount, 9))")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(5)
                        .background(Theme.warning, in: Circle())
                        .offset(x: 4, y: -size + 18)
                }
                Circle()
                    .fill(contact.online ? Theme.accent : Theme.muted)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Theme.background, lineWidth: 2))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contact.displayName)
    }

    private var identity: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(model.selectedContact?.displayName ?? "Walkie")
                    .font(.title.weight(.bold))
                if model.selectedContact?.favorite == true {
                    Image(systemName: "star.fill").foregroundStyle(Theme.warning)
                }
                if model.selectedContact?.muted == true {
                    Image(systemName: "bell.slash.fill").foregroundStyle(Theme.muted)
                }
            }
            Text(presenceText)
                .font(.subheadline)
                .foregroundStyle(holding ? Theme.accent : Theme.muted)
            HStack(spacing: 16) {
                Button("History") { showHistory = true }
                if let contact = model.selectedContact {
                    Button(contact.muted ? "Unmute" : "Mute") {
                        Task { await model.setMuted(contact, muted: !contact.muted) }
                    }
                    Button("Favorite") {
                        Task { await model.setFavorite(contact) }
                    }
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.accent)
        }
    }

    private func holdButton(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(holding ? 0.7 : 0.22), lineWidth: holding ? 6 : 3)
                .frame(width: size + 28, height: size + 28)
            Circle()
                .fill(holding ? Theme.accent : Theme.card)
                .frame(width: size, height: size)
            VStack(spacing: 8) {
                Image(systemName: holding ? "waveform" : "mic.fill")
                    .font(.system(size: size * 0.22, weight: .bold))
                Text(holding ? durationText : "HOLD TO TALK")
                    .font(.caption.weight(.bold))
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
                    guard let contact = model.selectedContact else {
                        holding = false
                        return
                    }
                    holding = false
                    Task { await model.finishTalk(to: contact) }
                }
        )
        .accessibilityLabel(holding ? "Release to send" : "Hold to talk")
        .opacity(model.selectedContact == nil ? 0.4 : 1)
        .disabled(model.selectedContact == nil)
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
            } else if !model.inbox.isEmpty {
                Text("Walkie clip ready")
                    .foregroundStyle(Theme.warning)
            } else {
                Text("Release to send")
                    .foregroundStyle(Theme.muted)
            }
        }
        .font(.subheadline)
        .frame(height: 28)
    }

    private var waveform: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(model.audio.levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 8 + level * 22)
            }
        }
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
        guard let contact = model.selectedContact else { return "Invite a friend to start" }
        return contact.online ? "Online" : "Offline · clip if needed"
    }

    private var connectionLabel: String {
        if holding { return "Talking" }
        return model.isRealtimeConnected ? "Live" : "Connecting…"
    }

    private var durationText: String {
        let seconds = Int(model.audio.recordingElapsed)
        return String(format: "LIVE  %d:%02d", seconds / 60, seconds % 60)
    }

    private func initials(for contact: Contact) -> String {
        let letters = contact.displayName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}
