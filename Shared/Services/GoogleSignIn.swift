import CryptoKit
import Foundation
#if os(iOS)
import AuthenticationServices
import UIKit
#endif

enum GoogleSignInError: LocalizedError {
    case notConfigured
    case cancelled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Google sign-in needs an iOS OAuth client ID in the app configuration."
        case .cancelled:
            return "Google sign-in was cancelled."
        case .failed(let message):
            return message
        }
    }
}

enum GoogleSignInService {
    static var isConfigured: Bool {
        !AppConfig.googleIOSClientID.isEmpty
    }

    #if os(iOS)
    @MainActor
    static func signIn() async throws -> (idToken: String, fullName: String?, nonce: String) {
        let clientID = AppConfig.googleIOSClientID
        guard !clientID.isEmpty else { throw GoogleSignInError.notConfigured }
        let reversed = AppConfig.googleReversedClientID
        guard !reversed.isEmpty else { throw GoogleSignInError.notConfigured }

        let nonce = randomNonce()
        let verifier = randomNonce(length: 64)
        let challenge = sha256Base64URL(verifier)
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: "\(reversed):/oauth2redirect"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "nonce", value: nonce),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        guard let authURL = components.url else { throw GoogleSignInError.failed("Could not start Google sign-in.") }

        let callback = try await GoogleAuthSession.shared.start(url: authURL, scheme: reversed)
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "code" })?
            .value else {
            throw GoogleSignInError.failed("Google did not return an authorization code.")
        }

        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = [
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": "\(reversed):/oauth2redirect",
        ]
        request.httpBody = body
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw GoogleSignInError.failed("Google token exchange failed.")
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let idToken = json?["id_token"] as? String else {
            throw GoogleSignInError.failed("Google did not return an ID token.")
        }
        return (idToken, nil, nonce)
    }
    #endif

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in charset.randomElement()! })
    }

    private static func sha256Base64URL(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

#if os(iOS)
@MainActor
private final class GoogleAuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuthSession()
    private var session: ASWebAuthenticationSession?

    func start(url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { callback, error in
                if let error {
                    let nsError = error as NSError
                    if nsError.domain == ASWebAuthenticationSessionErrorDomain,
                       nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        continuation.resume(throwing: GoogleSignInError.cancelled)
                    } else {
                        continuation.resume(throwing: GoogleSignInError.failed(error.localizedDescription))
                    }
                    return
                }
                guard let callback else {
                    continuation.resume(throwing: GoogleSignInError.failed("Google sign-in returned no callback."))
                    return
                }
                continuation.resume(returning: callback)
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(throwing: GoogleSignInError.failed("Could not present Google sign-in."))
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first ?? ASPresentationAnchor()
    }
}
#endif
