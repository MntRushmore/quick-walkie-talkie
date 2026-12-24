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
            VStack(spacing: pad ? 20 : 12) {
                topBar
                if pad {
                    iPadLayout
                } else {
                    phoneLayout(height: geo.size.height)
                }
            }
            .padding(.horizontal, pad ? 32 : 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: pad ? 1040 : .infinity, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .background(AppBackground())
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

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            circleButton("plus", label: "Invite someone") {
                showAdd = true
                Haptics.click()
            }
            Spacer(minLength: 4)
            VStack(spacing: 3) {
                Text("Quick Walkie Talkie")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    Circle()
                        .fill(model.isRealtimeConnected ? Theme.accent : Theme.warning)
                        .frame(width: 6, height: 6)
                    Text(connectionLabel)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            circleButton("gearshape.fill", label: "Settings") {
                showSettings = true
                Haptics.click()
            }
        }
    }

    private func circleButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Theme.card, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Phone

    private func phoneLayout(height: CGFloat) -> some View {
        let compact = height < 700
        let avatarSize: CGFloat = compact ? 56 : 68
        let buttonSize: CGFloat = min(compact ? 136 : 172, max(112, height * 0.25))
        return VStack(spacing: compact ? 10 : 14) {
            inviteOrClip
            if model.carouselContacts.isEmpty {
                Spacer(minLength: 0)
                emptyState
                Spacer(minLength: 0)
            } else {
                carousel(avatarSize: avatarSize)
                identity
                Spacer(minLength: 4)
                holdButton(size: buttonSize)
                statusLine
                Spacer(minLength: 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - iPad

    private var iPadLayout: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                inviteOrClip
                Text("Contacts")
                    .font(.headline)
                    .foregroundStyle(Theme.muted)
                if model.carouselContacts.isEmpty {
                    emptyState
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        contactGrid
                            .padding(.vertical, 4)
                    }
                }
            }
            .frame(maxWidth: 400, maxHeight: .infinity, alignment: .top)
            .padding(20)
            .background(Theme.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 28, style: .continuous))

            GeometryReader { geo in
                VStack(spacing: 18) {
                    if model.selectedContact != nil {
                        Spacer(minLength: 0)
                        identity
                        Spacer(minLength: 8)
                        holdButton(size: min(220, max(140, geo.size.height * 0.34)))
                        statusLine
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        emptyState
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(24)
            .background(Theme.card.opacity(0.5), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Pieces

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.accent)
            Text("No contacts yet")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text("Tap + to invite someone from Contacts. They must accept before you can talk.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button {
                showAdd = true
                Haptics.click()
            } label: {
                Label("Invite someone", systemImage: "plus")
            }
            .buttonStyle(AccentButtonStyle())
            .frame(maxWidth: 280)
        }
        .padding(24)
        .frame(maxWidth: 420)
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
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .tint(Theme.accent)
        }
    }

    private func inviteCard(_ invite: Invite) -> some View {
        VStack(spacing: 12) {
            Text("\(invite.from?.displayName ?? invite.phone) invited you")
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Accept") { Task { await model.accept(invite) } }
                    .buttonStyle(AccentButtonStyle())
                Button("Decline") { Task { await model.decline(invite) } }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.danger.opacity(0.9), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func carousel(avatarSize: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(model.carouselContacts) { contact in
                    avatarItem(contact, size: avatarSize)
                        .id(contact.id)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $scrolledID, anchor: .center)
        .onChange(of: scrolledID) { _, id in
            guard let id, id != model.selectedContactID else { return }
            model.selectContact(id)
            Haptics.detent()
        }
    }

    private func avatarItem(_ contact: Contact, size: CGFloat) -> some View {
        let selected = contact.id == model.selectedContactID
        return Button {
            model.selectContact(contact.id)
            scrolledID = contact.id
            Haptics.click()
        } label: {
            VStack(spacing: 6) {
                avatar(contact, size: selected ? size : size * 0.82)
                    .frame(width: size, height: size)
                Text(contact.displayName)
                    .font(.caption2.weight(selected ? .bold : .medium))
                    .foregroundStyle(selected ? .white : Theme.muted)
                    .lineLimit(1)
                    .frame(width: size + 16)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contact.displayName)
    }

    private var contactGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 14)], spacing: 16) {
            ForEach(model.carouselContacts) { contact in
                let selected = contact.id == model.selectedContactID
                Button {
                    model.selectContact(contact.id)
                    Haptics.click()
                } label: {
                    VStack(spacing: 8) {
                        avatar(contact, size: 68)
                        Text(contact.displayName)
                            .font(.caption.weight(selected ? .bold : .semibold))
                            .lineLimit(1)
                            .foregroundStyle(selected ? .white : Theme.muted)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func avatar(_ contact: Contact, size: CGFloat) -> some View {
        let selected = contact.id == model.selectedContactID
        return ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(selected ? Theme.accent.opacity(0.22) : Theme.card)
                .overlay(Circle().stroke(selected ? Theme.accent : Color.white.opacity(0.12), lineWidth: selected ? 3 : 1))
                .frame(width: size, height: size)
                .overlay(
                    Text(initials(for: contact))
                        .font(selected ? .title2.weight(.bold) : .headline)
                        .foregroundStyle(selected ? .white : Theme.muted)
                )
            Circle()
                .fill(contact.online ? Theme.accent : Theme.muted)
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(Theme.background, lineWidth: 2))
        }
        .overlay(alignment: .topTrailing) {
            if contact.unreadCount > 0 {
                Text("\(min(contact.unreadCount, 9))")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.black)
                    .padding(5)
                    .background(Theme.warning, in: Circle())
                    .offset(x: 4, y: -4)
            }
        }
    }

    private var identity: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(model.selectedContact?.displayName ?? "Walkie")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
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
                .lineLimit(1)
            HStack(spacing: 8) {
                pill("History", symbol: "clock.arrow.circlepath") { showHistory = true }
                if let contact = model.selectedContact {
                    pill(contact.muted ? "Unmute" : "Mute", symbol: contact.muted ? "bell" : "bell.slash") {
                        Task { await model.setMuted(contact, muted: !contact.muted) }
                    }
                    pill(contact.favorite ? "Favorited" : "Favorite", symbol: contact.favorite ? "star.fill" : "star") {
                        Task { await model.setFavorite(contact) }
                    }
                }
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    private func pill(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func holdButton(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(holding ? 0.18 : 0.06))
                .frame(width: size + 36, height: size + 36)
            Circle()
                .stroke(Theme.accent.opacity(holding ? 0.8 : 0.28), lineWidth: holding ? 6 : 3)
                .frame(width: size + 20, height: size + 20)
            Circle()
                .fill(holding ? Theme.accent : Theme.card)
                .overlay(Circle().stroke(Color.white.opacity(holding ? 0 : 0.08), lineWidth: 1))
                .frame(width: size, height: size)
            VStack(spacing: 8) {
                Image(systemName: holding ? "waveform" : "mic.fill")
                    .font(.system(size: size * 0.24, weight: .bold))
                Text(holding ? durationText : "HOLD TO TALK")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(holding ? .black : .white)
        }
        .frame(width: size + 36, height: size + 36)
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
        .animation(.easeOut(duration: 0.15), value: holding)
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
                Text("Hold the button, release to send")
                    .foregroundStyle(Theme.muted)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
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

/// Shared dark background with a soft accent glow at the top.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(
                colors: [Theme.accent.opacity(0.10), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 420
            )
        }
        .ignoresSafeArea()
    }
}
