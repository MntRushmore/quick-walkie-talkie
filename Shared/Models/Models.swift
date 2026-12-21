import Foundation

struct UserProfile: Codable, Equatable, Identifiable {
    let id: String
    var displayName: String
    var phone: String?
    var hasApple: Bool
    var needsPhone: Bool
}

struct Contact: Codable, Equatable, Identifiable, Hashable {
    let id: String
    var displayName: String
    var phone: String?
    var online: Bool

    static let echo = Contact(id: "echo", displayName: "Echo Test", phone: nil, online: true)
}

struct InvitePerson: Codable, Equatable {
    let id: String
    let displayName: String
}

struct Invite: Codable, Equatable, Identifiable {
    let id: String
    let status: String
    let phone: String
    let createdAt: Double
    let from: InvitePerson?
    let to: InvitePerson?
}

struct InviteList: Codable {
    let incoming: [Invite]
    let outgoing: [Invite]
}

struct VoiceClip: Codable, Equatable, Identifiable {
    let id: String
    let fromUserId: String
    let toUserId: String
    let mime: String
    let durationMs: Int
    let createdAt: Double
    let expiresAt: Double
}

struct AuthResponse: Codable {
    let token: String
    let user: UserProfile
}

struct OTPResponse: Codable {
    let ok: Bool
    let phone: String
    let expiresInSec: Int
    let devCode: String?
}

struct APIErrorBody: Codable {
    let error: String
}

enum AppRoute: Hashable {
    case talk(Contact)
    case add
    case settings
    case contacts
    case invites
    case linkPhone
    case blocked
}
