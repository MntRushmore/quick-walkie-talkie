import Foundation

struct UserProfile: Codable, Equatable, Identifiable {
    let id: String
    var displayName: String
    var phone: String?
    var hasApple: Bool
    var hasGoogle: Bool
    var needsPhone: Bool

    enum CodingKeys: String, CodingKey {
        case id, displayName, phone, hasApple, hasGoogle, needsPhone
    }

    init(id: String, displayName: String, phone: String?, hasApple: Bool, hasGoogle: Bool = false, needsPhone: Bool) {
        self.id = id
        self.displayName = displayName
        self.phone = phone
        self.hasApple = hasApple
        self.hasGoogle = hasGoogle
        self.needsPhone = needsPhone
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        hasApple = try container.decodeIfPresent(Bool.self, forKey: .hasApple) ?? false
        hasGoogle = try container.decodeIfPresent(Bool.self, forKey: .hasGoogle) ?? false
        needsPhone = try container.decodeIfPresent(Bool.self, forKey: .needsPhone) ?? (phone == nil)
    }
}

struct Contact: Codable, Equatable, Identifiable, Hashable {
    let id: String
    var displayName: String
    var legalName: String?
    var nickname: String?
    var phone: String?
    var online: Bool
    var muted: Bool
    var favorite: Bool
    var unreadCount: Int

    enum CodingKeys: String, CodingKey {
        case id, displayName, legalName, nickname, phone, online, muted, favorite, unreadCount
    }

    init(
        id: String,
        displayName: String,
        phone: String?,
        online: Bool,
        legalName: String? = nil,
        nickname: String? = nil,
        muted: Bool = false,
        favorite: Bool = false,
        unreadCount: Int = 0
    ) {
        self.id = id
        self.displayName = displayName
        self.legalName = legalName
        self.nickname = nickname
        self.phone = phone
        self.online = online
        self.muted = muted
        self.favorite = favorite
        self.unreadCount = unreadCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        legalName = try container.decodeIfPresent(String.self, forKey: .legalName)
        nickname = try container.decodeIfPresent(String.self, forKey: .nickname)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        online = try container.decodeIfPresent(Bool.self, forKey: .online) ?? false
        muted = try container.decodeIfPresent(Bool.self, forKey: .muted) ?? false
        favorite = try container.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        unreadCount = try container.decodeIfPresent(Int.self, forKey: .unreadCount) ?? 0
    }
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
    var playedAt: Double? = nil
    var deliveredAt: Double? = nil

    var isPlayed: Bool { playedAt != nil }
    var isDelivered: Bool { deliveredAt != nil }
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

struct ContactWrap: Codable {
    let contact: Contact
}

enum AppRoute: Hashable {
    case talk(Contact)
    case add
    case settings
    case contacts
    case invites
    case linkPhone
    case blocked
    case history(Contact)
}
