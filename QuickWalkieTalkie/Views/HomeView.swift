import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var holding = false
    @State private var crown = 0.0
    @State private var scrolledID: String?

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let w = geo.size.width
            let compact = h < 180
            let hasBanner = model.incomingInvites.first != nil || pendingClip != nil
            let carouselHeight: CGFloat = compact ? 38 : 46
            // Size the talk button from the space left after the fixed rows so nothing overlaps.
            let reserved: CGFloat = 28 + (hasBanner ? 30 : 0) + carouselHeight + (compact ? 28 : 34) + 16 + 16
            let buttonSize = max(52, min(compact ? 70 : 86, w * 0.46, h - reserved))

            VStack(spacing: compact ? 2 : 4) {
                topBar
                if let invite = model.incomingInvites.first {
                    invitePrompt(invite)
                } else if let clip = pendingClip {
                    clipPrompt(clip)
                }
                if model.carouselContacts.isEmpty {
                    Spacer(minLength: 0)
                    emptyState
                    Spacer(minLength: 0)
                } else {
                    carousel(selectedSize: carouselHeight - 6)
                        .frame(height: carouselHeight)
                    identity
                    Spacer(minLength: 2)
                    holdButton(size: buttonSize)
                    statusLine
                }
            }
            .frame(width: w, height: h)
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
                    .frame(width: 28, height: 28)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Invite someone")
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
                Image(systemName: "gearshape.fill")
                    .font(.caption.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .frame(height: 28)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.title3)
                .foregroundStyle(Theme.accent)
            Text("No contacts yet")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            NavigationLink(value: AppRoute.add) {
                Label("Invite", systemImage: "plus")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .foregroundStyle(.black)
        }
    }

    private func carousel(selectedSize: CGFloat) -> some View {
        GeometryReader { geo in
            let sidePad = max((geo.size.width - (selectedSize + 2)) / 2, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.carouselContacts) { contact in
                        avatar(contact, selectedSize: selectedSize)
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
    }

    private func avatar(_ contact: Contact, selectedSize: CGFloat) -> some View {
        let selected = contact.id == model.selectedContactID
        let size = selected ? selectedSize : selectedSize * 0.7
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
                            .stroke(selected ? Theme.accent : Color.white.opacity(0.14), lineWidth: selected ? 2.5 : 1)
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Text(initials(for: contact))
                            .font(selected ? .headline : .caption2)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(selected ? Color.white : Theme.muted)
                    )
                if selected {
                    Circle()
                        .fill(contact.online ? Theme.accent : Theme.muted)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Theme.background, lineWidth: 1.5))
                }
            }
            .overlay(alignment: .topTrailing) {
                if contact.unreadCount > 0 {
                    Circle()
                        .fill(Theme.warning)
                        .frame(width: 8, height: 8)
                }
            }
            .opacity(selected ? 1 : 0.55)
            .frame(width: selectedSize + 2, height: selectedSize + 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(contact.displayName)
    }

    private var identity: some View {
        VStack(spacing: 0) {
            Text(model.selectedContact?.displayName ?? "Walkie")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(presenceText)
                .font(.caption2)
                .foregroundStyle(holding ? Theme.accent : Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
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
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(height: 16)
    }

    private var waveform: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(model.audio.levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 3, height: 4 + level * 10)
            }
        }
    }

    private func invitePrompt(_ invite: Invite) -> some View {
        HStack(spacing: 4) {
            Text(invite.from?.displayName ?? invite.phone)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Button {
                Task { await model.accept(invite) }
            } label: {
                Image(systemName: "checkmark")
            }
            .tint(Theme.accent)
            .accessibilityLabel("Accept invite")
            Button {
                Task { await model.decline(invite) }
            } label: {
                Image(systemName: "xmark")
            }
            .tint(Theme.danger)
            .accessibilityLabel("Decline invite")
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .frame(height: 28)
    }

    private func clipPrompt(_ clip: VoiceClip) -> some View {
        Button {
            Task { await model.playClip(clip) }
        } label: {
            Label("Play walkie", systemImage: "play.circle.fill")
                .font(.caption2)
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .tint(Theme.accent)
        .frame(height: 28)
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
