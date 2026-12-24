import Combine
import Foundation
import UserNotifications
#if os(watchOS)
import ClockKit
import WatchKit
#elseif os(iOS)
import UIKit
#endif

@MainActor
final class AppModel: ObservableObject {
    @Published var user: UserProfile?
    @Published var contacts: [Contact] = []
    @Published var incomingInvites: [Invite] = []
    @Published var outgoingInvites: [Invite] = []
    @Published var inbox: [VoiceClip] = []
    @Published var history: [VoiceClip] = []
    @Published var blocked: [BlockedPerson] = []
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    @Published var isBusy = false
    @Published var incomingFrom: String?
    @Published var pendingClipToPlay: VoiceClip?
    @Published var selectedContactID: String = ""
    @Published private(set) var recentIDs: [String] = UserDefaults.standard.stringArray(forKey: "qwt.recentTalk") ?? []
    @Published var isRealtimeConnected = false
    @Published var talkScreenEpoch = 0
    @Published var lastSendStatus: String?
    @Published var showOnboarding = !AppSettings.didOnboard
    @Published var pendingInviteMessage: InviteMessageDraft?
    @Published var needsNotificationPrompt = false

    let api = APIClient()
    let audio = AudioService()
    let realtime = RealtimeClient()
    private var cancellables = Set<AnyCancellable>()
    private var pollTimer: Timer?
    private var pendingPushToken: String?
    private let appleSignIn = AppleSignInCoordinator()

    /// A saved token means signed in; the profile may still be loading while the free server wakes up.
    var isSignedIn: Bool { api.token != nil }

    var carouselContacts: [Contact] {
        contacts.sorted { lhs, rhs in
            if lhs.favorite != rhs.favorite { return lhs.favorite && !rhs.favorite }
            let left = recentIDs.firstIndex(of: lhs.id) ?? Int.max
            let right = recentIDs.firstIndex(of: rhs.id) ?? Int.max
            if left != right { return left < right }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    var selectedContact: Contact? {
        carouselContacts.first(where: { $0.id == selectedContactID }) ?? carouselContacts.first
    }

    func selectContact(_ id: String) {
        guard carouselContacts.contains(where: { $0.id == id }) else { return }
        selectedContactID = id
        Task { await loadHistory() }
    }

    func markRecent(_ id: String, focus: Bool = false) {
        var order = recentIDs.filter { $0 != id }
        order.insert(id, at: 0)
        recentIDs = Array(order.prefix(24))
        UserDefaults.standard.set(recentIDs, forKey: "qwt.recentTalk")
        if focus {
            selectedContactID = id
        }
        syncSelection()
    }

    func syncSelection() {
        if carouselContacts.isEmpty {
            selectedContactID = ""
            return
        }
        if !carouselContacts.contains(where: { $0.id == selectedContactID }) {
            selectedContactID = carouselContacts.first?.id ?? ""
        }
    }

    func showTalkScreen() {
        talkScreenEpoch += 1
    }

    init() {
        realtime.onEvent = { [weak self] event in
            self?.handleRealtime(event)
        }
        realtime.onConnectionChange = { [weak self] connected in
            self?.isRealtimeConnected = connected
        }
        audio.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }.store(in: &cancellables)
        #if DEBUG && targetEnvironment(simulator)
        if ScreenshotMode.isActive { return }
        #endif
        if let token = KeychainStore.loadToken() {
            api.token = token
            // Show the cached profile right away so a slow or unreachable server never looks like a sign-out.
            user = SessionProfileCache.load()
            Task { await restoreSession() }
        }
        Task { await api.wake() }
    }

    func restoreSession() async {
        var attempt = 0
        while api.token != nil {
            do {
                let profile = try await api.me()
                user = profile
                SessionProfileCache.save(profile)
                await refreshAll()
                connectRealtime()
                requestPush()
                startPolling()
                return
            } catch APIClientError.unauthorized {
                // The server rejected the session: this is the only case that signs out locally.
                signOutLocal()
                return
            } catch {
                // Network error, timeout, or the free server waking up: keep the session and retry.
                attempt += 1
                let delay = UInt64(min(30, 2 * attempt)) * 1_000_000_000
                try? await Task.sleep(nanoseconds: delay)
            }
        }
    }

    func completeSignIn(_ response: AuthResponse) async {
        api.token = response.token
        KeychainStore.saveToken(response.token)
        user = response.user
        SessionProfileCache.save(response.user)
        await refreshAll()
        connectRealtime()
        requestPush()
        startPolling()
        if let pendingPushToken {
            await registerPushToken(pendingPushToken)
        }
        if let favorite = AppSettings.favoriteContactID {
            selectContact(favorite)
        }
        Haptics.success()
    }

    func signInWithApple() async {
        do {
            await api.wake()
            let result = try await appleSignIn.signIn()
            let response = try await api.signInApple(identityToken: result.identityToken, fullName: result.fullName, nonce: result.nonce)
            await completeSignIn(response)
        } catch let error as AppleSignInError {
            if case .cancelled = error { return }
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signInWithGoogle() async {
        #if os(iOS)
        do {
            await api.wake()
            let result = try await GoogleSignInService.signIn()
            let response = try await api.signInGoogle(identityToken: result.idToken, fullName: result.fullName, nonce: result.nonce)
            await completeSignIn(response)
        } catch let error as GoogleSignInError {
            if case .cancelled = error { return }
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
        #else
        errorMessage = "Google sign-in is available on iPhone, iPad, and Android. Use Sign in with Apple or a phone number on Apple Watch."
        #endif
    }

    func refreshAll() async {
        guard api.token != nil else { return }
        #if DEBUG && targetEnvironment(simulator)
        if ScreenshotMode.isActive { return }
        #endif
        if user == nil {
            // Session kept through an earlier network failure before any profile was cached.
            do {
                let profile = try await api.me()
                user = profile
                SessionProfileCache.save(profile)
            } catch APIClientError.unauthorized {
                signOutLocal()
                return
            } catch {
                return
            }
        } else if let user {
            SessionProfileCache.save(user)
        }
        do {
            async let contactsTask = api.contacts()
            async let invitesTask = api.invites()
            async let inboxTask = api.inbox()
            contacts = try await contactsTask
            let invites = try await invitesTask
            incomingInvites = invites.incoming
            outgoingInvites = invites.outgoing
            inbox = try await inboxTask
            if let favorite = contacts.first(where: \.favorite) {
                AppSettings.favoriteContactID = favorite.id
            }
            syncSelection()
            updateComplication()
        } catch APIClientError.unauthorized {
            signOutLocal()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadHistory() async {
        guard let contact = selectedContact else {
            history = []
            return
        }
        do {
            history = try await api.history(withUserId: contact.id)
        } catch {
            history = []
        }
    }

    func sendInvite(phone: String, contactName: String? = nil) async -> Bool {
        guard let e164 = PhoneNumber.toE164(phone) else {
            errorMessage = "Enter a valid phone number."
            return false
        }
        isBusy = true
        defer { isBusy = false }
        do {
            try await api.sendInvite(phone: e164)
            await refreshAll()
            Haptics.success()
            statusMessage = "Invite sent. They must Accept before you can talk."
            pendingInviteMessage = InviteMessageDraft(
                phone: e164,
                body: InviteCopy.message(from: user?.displayName),
                contactName: contactName
            )
            return true
        } catch {
            errorMessage = error.localizedDescription
            Haptics.failure()
            return false
        }
    }

    func accept(_ invite: Invite) async {
        do {
            try await api.acceptInvite(id: invite.id)
            Haptics.success()
            await refreshAll()
            if let id = invite.from?.id {
                markRecent(id, focus: true)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func decline(_ invite: Invite) async {
        do {
            try await api.declineInvite(id: invite.id)
            await refreshAll()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ contact: Contact) async {
        do {
            try await api.removeContact(id: contact.id)
            await refreshAll()
            syncSelection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func block(_ contact: Contact) async {
        do {
            try await api.blockContact(id: contact.id)
            Haptics.success()
            await refreshAll()
            syncSelection()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setNickname(_ contact: Contact, nickname: String) async {
        do {
            let updated = try await api.updateContact(id: contact.id, nickname: nickname)
            replaceContact(updated)
            Haptics.success()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setMuted(_ contact: Contact, muted: Bool) async {
        do {
            let updated = try await api.updateContact(id: contact.id, muted: muted)
            replaceContact(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setFavorite(_ contact: Contact) async {
        do {
            let updated = try await api.updateContact(id: contact.id, favorite: true)
            AppSettings.favoriteContactID = contact.id
            await refreshAll()
            replaceContact(updated)
            selectContact(contact.id)
            statusMessage = "\(updated.displayName) is your favorite"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadBlocks() async {
        do {
            blocked = try await api.blocks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unblock(_ person: BlockedPerson) async {
        guard let id = person.userId else { return }
        do {
            try await api.unblock(id: id)
            await loadBlocks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() async {
        try? await api.logout()
        signOutLocal()
    }

    func deleteAccount() async {
        do {
            try await api.deleteAccount()
            signOutLocal()
            Haptics.success()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func registerPushToken(_ token: String) async {
        pendingPushToken = token
        guard api.token != nil else { return }
        try? await api.registerPushToken(token, platform: PushPlatform.current)
    }

    func updateDisplayName(_ name: String) async -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Display name must be 1–40 characters."
            return false
        }
        do {
            user = try await api.updateDisplayName(trimmed)
            if let user { SessionProfileCache.save(user) }
            Haptics.success()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshAll()
            }
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func handlePush(clipId: String?, fromUserId: String) {
        Haptics.invite()
        Task {
            await refreshAll()
            if !fromUserId.isEmpty {
                markRecent(fromUserId, focus: true)
            }
            if let clipId {
                pendingClipToPlay = inbox.first(where: { $0.id == clipId }) ?? history.first(where: { $0.id == clipId }) ?? VoiceClip(
                    id: clipId,
                    fromUserId: fromUserId,
                    toUserId: user?.id ?? "",
                    mime: "audio/mp4",
                    durationMs: 0,
                    createdAt: 0,
                    expiresAt: 0
                )
            }
            await loadHistory()
        }
    }

    func playClip(_ clip: VoiceClip) async {
        do {
            let data = try await api.downloadClip(id: clip.id)
            try audio.play(data)
            try await api.markPlayed(id: clip.id)
            pendingClipToPlay = nil
            if !clip.fromUserId.isEmpty {
                markRecent(clip.fromUserId, focus: true)
            }
            await refreshAll()
            await loadHistory()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func startTalk(to contact: Contact) async {
        errorMessage = nil
        lastSendStatus = nil
        let allowed = await audio.requestPermission()
        guard allowed else {
            errorMessage = "Microphone access is required to talk."
            return
        }
        do {
            try audio.startRecording()
            Haptics.press()
            markRecent(contact.id)
            selectContact(contact.id)
            realtime.send(["type": "talk_start", "toUserId": contact.id])
        } catch {
            errorMessage = "Could not start recording."
        }
    }

    func finishTalk(to contact: Contact) async {
        guard let recorded = audio.stopRecording() else { return }
        Haptics.release()
        let nonce = UUID().uuidString
        lastSendStatus = "Sending…"
        realtime.send([
            "type": "talk_end",
            "toUserId": contact.id,
            "durationMs": recorded.durationMs,
            "mime": "audio/mp4",
            "audio": recorded.data.base64EncodedString(),
            "clientNonce": nonce,
        ])
        do {
            let clip = try await api.uploadClip(toUserId: contact.id, audio: recorded.data, durationMs: recorded.durationMs, clientNonce: nonce)
            lastSendStatus = clip.isDelivered ? "Delivered" : "Sent"
            await loadHistory()
        } catch {
            lastSendStatus = isRealtimeConnected ? "Sent live" : "Could not send"
            if !isRealtimeConnected {
                errorMessage = error.localizedDescription
            }
        }
    }

    func finishOnboarding() {
        AppSettings.didOnboard = true
        showOnboarding = false
    }

    private func replaceContact(_ contact: Contact) {
        contacts = contacts.map { $0.id == contact.id ? contact : $0 }
    }

    private func connectRealtime() {
        guard let token = api.token else { return }
        realtime.connect(token: token)
    }

    func requestPush() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                if settings.authorizationStatus == .notDetermined {
                    self.needsNotificationPrompt = true
                } else if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
                    self.registerForRemoteNotifications()
                }
            }
        }
    }

    func confirmNotificationPermission() {
        needsNotificationPrompt = false
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async {
                self.registerForRemoteNotifications()
            }
        }
    }

    private func registerForRemoteNotifications() {
        #if os(watchOS)
        WKApplication.shared().registerForRemoteNotifications()
        #elseif os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #endif
    }

    private func handleRealtime(_ event: [String: Any]) {
        let type = event["type"] as? String ?? ""
        switch type {
        case "presence":
            if let userId = event["userId"] as? String, let online = event["online"] as? Bool {
                contacts = contacts.map { contact in
                    var copy = contact
                    if copy.id == userId { copy.online = online }
                    return copy
                }
            }
        case "invite", "invite_accepted":
            Haptics.invite()
            Task { await refreshAll() }
        case "incoming_start":
            incomingFrom = event["fromName"] as? String ?? "Friend"
            if let fromUserId = event["fromUserId"] as? String {
                markRecent(fromUserId, focus: true)
            }
            Haptics.incoming()
        case "incoming_end":
            incomingFrom = nil
            if let audio = event["audio"] as? String, let data = Data(base64Encoded: audio) {
                try? self.audio.play(data)
                Haptics.incoming()
            } else if let clipId = event["clipId"] as? String {
                Task { await playClip(VoiceClip(id: clipId, fromUserId: event["fromUserId"] as? String ?? "", toUserId: "", mime: "audio/mp4", durationMs: 0, createdAt: 0, expiresAt: 0)) }
            }
            Task { await loadHistory() }
        case "clip_ready":
            if let fromUserId = event["fromUserId"] as? String {
                markRecent(fromUserId, focus: true)
            }
            Haptics.incoming()
            Task {
                await refreshAll()
                await loadHistory()
            }
        default:
            break
        }
    }

    private func updateComplication() {
        #if os(watchOS)
        let unread = contacts.reduce(0) { $0 + $1.unreadCount }
        UserDefaults.standard.set(unread, forKey: "qwt.unreadTotal")
        UserDefaults.standard.set(selectedContact?.displayName ?? "Walkie", forKey: "qwt.favoriteName")
        CLKComplicationServer.sharedInstance().activeComplications?.forEach {
            CLKComplicationServer.sharedInstance().reloadTimeline(for: $0)
        }
        #endif
    }

    private func signOutLocal() {
        stopPolling()
        realtime.disconnect()
        KeychainStore.clear()
        SessionProfileCache.clear()
        api.token = nil
        user = nil
        contacts = []
        incomingInvites = []
        outgoingInvites = []
        inbox = []
        history = []
        selectedContactID = ""
        isRealtimeConnected = false
        lastSendStatus = nil
    }
}

struct InviteMessageDraft: Identifiable, Equatable {
    var id: String { phone }
    let phone: String
    let body: String
    let contactName: String?
}

/// Last known signed-in profile, kept on device so the app stays signed in while the server is unreachable.
enum SessionProfileCache {
    private static let key = "qwt.cachedProfile"

    static func save(_ profile: UserProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func load() -> UserProfile? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(UserProfile.self, from: data)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
