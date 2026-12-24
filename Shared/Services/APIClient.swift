import Foundation
#if os(iOS)
import UIKit
#endif

enum APIClientError: LocalizedError {
    case message(String)
    case unauthorized

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .unauthorized: return "Please sign in again."
        }
    }
}

final class APIClient {
    var token: String?

    func requestOTP(phone: String) async throws -> OTPResponse {
        try await post("/auth/otp/request", body: ["phone": phone], authed: false)
    }

    func verifyOTP(phone: String, code: String) async throws -> AuthResponse {
        try await post("/auth/otp/verify", body: ["phone": phone, "code": code], authed: false)
    }

    func signInApple(identityToken: String, fullName: String?, nonce: String?) async throws -> AuthResponse {
        var body: [String: String] = ["identityToken": identityToken]
        if let fullName, !fullName.isEmpty { body["fullName"] = fullName }
        if let nonce, !nonce.isEmpty { body["nonce"] = nonce }
        return try await post("/auth/apple", body: body, authed: false)
    }

    func signInGoogle(identityToken: String, fullName: String?, nonce: String?) async throws -> AuthResponse {
        var body: [String: String] = ["identityToken": identityToken]
        if let fullName, !fullName.isEmpty { body["fullName"] = fullName }
        if let nonce, !nonce.isEmpty { body["nonce"] = nonce }
        return try await post("/auth/google", body: body, authed: false)
    }

    func wake() async {
        var request = URLRequest(url: url("/health"))
        request.timeoutInterval = 45
        _ = try? await URLSession.shared.data(for: request)
    }

    func me() async throws -> UserProfile {
        let response: MeResponse = try await get("/me")
        return response.user
    }

    func logout() async throws {
        let _: OKResponse = try await post("/auth/logout", body: [String: String]())
    }

    func deleteAccount() async throws {
        let _: OKResponse = try await send("/me", method: "DELETE")
    }

    func signInFirebase(idToken: String) async throws -> AuthResponse {
        try await post("/auth/firebase", body: ["idToken": idToken], authed: false)
    }

    func linkPhoneFirebase(idToken: String) async throws -> UserProfile {
        let response: MeResponse = try await post("/auth/link-phone/firebase", body: ["idToken": idToken])
        return response.user
    }

    func requestLinkPhone(phone: String) async throws -> OTPResponse {
        try await post("/auth/link-phone/request", body: ["phone": phone])
    }

    func verifyLinkPhone(phone: String, code: String) async throws -> UserProfile {
        let response: MeResponse = try await post("/auth/link-phone/verify", body: ["phone": phone, "code": code])
        return response.user
    }

    func updateDisplayName(_ displayName: String) async throws -> UserProfile {
        let response: MeResponse = try await send("/me", method: "PATCH", body: ["displayName": displayName])
        return response.user
    }

    func registerPushToken(_ token: String, platform: String = PushPlatform.current) async throws {
        let _: DeviceResponse = try await post("/devices/push", body: ["token": token, "platform": platform])
    }

    func lookup(phone: String) async throws -> LookupResponse {
        try await post("/contacts/lookup", body: ["phone": phone])
    }

    func sendInvite(phone: String) async throws {
        let _: InviteWrap = try await post("/invites", body: ["phone": phone])
    }

    func invites() async throws -> InviteList {
        try await get("/invites")
    }

    func acceptInvite(id: String) async throws {
        let _: OKResponse = try await post("/invites/\(id)/accept", body: [String: String]())
    }

    func declineInvite(id: String) async throws {
        let _: OKResponse = try await post("/invites/\(id)/decline", body: [String: String]())
    }

    func contacts() async throws -> [Contact] {
        let response: ContactList = try await get("/contacts")
        return response.contacts
    }

    func removeContact(id: String) async throws {
        let _: OKResponse = try await send("/contacts/\(id)", method: "DELETE")
    }

    func blockContact(id: String) async throws {
        let _: OKResponse = try await post("/contacts/\(id)/block", body: [String: String]())
    }

    func blocks() async throws -> [BlockedPerson] {
        let response: BlockList = try await get("/blocks")
        return response.blocks
    }

    func unblock(id: String) async throws {
        let _: OKResponse = try await send("/blocks/\(id)", method: "DELETE")
    }

    func uploadClip(toUserId: String, audio: Data, durationMs: Int, clientNonce: String) async throws -> VoiceClip {
        let wrap: ClipWrap = try await post(
            "/clips",
            body: ClipUploadRequest(
                toUserId: toUserId,
                audio: audio.base64EncodedString(),
                mime: "audio/mp4",
                durationMs: durationMs,
                clientNonce: clientNonce
            )
        )
        return wrap.clip
    }

    func history(withUserId: String) async throws -> [VoiceClip] {
        let response: ClipList = try await get("/clips/history?withUserId=\(withUserId)")
        return response.clips
    }

    func updateContact(id: String, nickname: String? = nil, muted: Bool? = nil, favorite: Bool? = nil) async throws -> Contact {
        var body: [String: AnyEncodable] = [:]
        if let nickname { body["nickname"] = AnyEncodable(nickname) }
        if let muted { body["muted"] = AnyEncodable(muted) }
        if let favorite { body["favorite"] = AnyEncodable(favorite) }
        let wrap: ContactWrap = try await send("/contacts/\(id)", method: "PATCH", body: ContactPatch(nickname: nickname, muted: muted, favorite: favorite))
        return wrap.contact
    }

    func inbox() async throws -> [VoiceClip] {
        let response: ClipList = try await get("/clips/inbox")
        return response.clips
    }

    func downloadClip(id: String) async throws -> Data {
        var request = URLRequest(url: url("/clips/\(id)/audio"))
        request.httpMethod = "GET"
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        var (data, response) = try await URLSession.shared.data(for: request)
        if token != nil, (response as? HTTPURLResponse)?.statusCode == 401 {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            (data, response) = try await URLSession.shared.data(for: request)
        }
        try throwIfNeeded(data: data, response: response)
        return data
    }

    func markPlayed(id: String) async throws {
        let _: OKResponse = try await post("/clips/\(id)/played", body: [String: String]())
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try await send(path, method: "GET")
    }

    private func post<T: Decodable, B: Encodable>(_ path: String, body: B, authed: Bool = true) async throws -> T {
        try await send(path, method: "POST", body: body, authed: authed)
    }

    private func send<T: Decodable>(_ path: String, method: String, authed: Bool = true) async throws -> T {
        try await send(path, method: method, body: Optional<String>.none, authed: authed)
    }

    private func send<T: Decodable, B: Encodable>(_ path: String, method: String, body: B?, authed: Bool = true) async throws -> T {
        var request = URLRequest(url: url(path))
        request.timeoutInterval = 45
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authed, let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        var (data, response) = try await URLSession.shared.data(for: request)
        if authed, token != nil, (response as? HTTPURLResponse)?.statusCode == 401 {
            // Only a 401 that persists after one retry counts as a rejected session.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            (data, response) = try await URLSession.shared.data(for: request)
        }
        try throwIfNeeded(data: data, response: response)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func url(_ path: String) -> URL {
        URL(string: path, relativeTo: AppConfig.apiBaseURL)!.absoluteURL
    }

    private func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 401 { throw APIClientError.unauthorized }
        if (200..<300).contains(http.statusCode) { return }
        if let body = try? JSONDecoder().decode(APIErrorBody.self, from: data) {
            throw APIClientError.message(body.error)
        }
        throw APIClientError.message("Request failed (\(http.statusCode)).")
    }
}

struct MeResponse: Codable { let user: UserProfile }
struct OKResponse: Codable { let ok: Bool }
struct DeviceResponse: Codable {
    let ok: Bool
    let platform: String?
}

enum PushPlatform {
    static var current: String {
        #if os(watchOS)
        return "watchos"
        #elseif os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad ? "ipados" : "ios"
        #else
        return "ios"
        #endif
    }
}
struct ContactList: Codable { let contacts: [Contact] }
struct InviteWrap: Codable { let invite: Invite }
struct ClipList: Codable { let clips: [VoiceClip] }
struct ClipWrap: Codable { let clip: VoiceClip }
struct ClipUploadRequest: Encodable {
    let toUserId: String
    let audio: String
    let mime: String
    let durationMs: Int
    let clientNonce: String
}

struct ContactPatch: Encodable {
    let nickname: String?
    let muted: Bool?
    let favorite: Bool?
}

struct AnyEncodable: Encodable {
    private let encodeFunc: (Encoder) throws -> Void
    init<T: Encodable>(_ value: T) {
        encodeFunc = value.encode
    }
    func encode(to encoder: Encoder) throws {
        try encodeFunc(encoder)
    }
}
struct LookupResponse: Codable {
    let phone: String
    let registered: Bool
    let displayName: String?
}
struct BlockedPerson: Codable, Identifiable {
    var id: String { userId ?? phone ?? displayName }
    let userId: String?
    let phone: String?
    let displayName: String
}
struct BlockList: Codable { let blocks: [BlockedPerson] }
