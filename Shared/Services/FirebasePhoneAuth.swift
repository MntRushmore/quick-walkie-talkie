import Foundation
#if os(iOS) && canImport(FirebaseCore) && canImport(FirebaseAuth)
import FirebaseCore
import FirebaseAuth
import UIKit
#endif

enum FirebasePhoneError: LocalizedError {
    case notConfigured
    case missingVerification
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Phone verification is not set up in this build yet. Sign in with Apple or Google instead."
        case .missingVerification:
            return "Send a new code and try again."
        case .failed(let message):
            return message
        }
    }
}

/// Phone verification through Firebase Authentication. The SMS is sent by Firebase;
/// the resulting Firebase ID token is exchanged with the Quick Walkie Talkie server.
@MainActor
enum FirebasePhoneAuth {
    static var isAvailable: Bool {
        #if os(iOS) && canImport(FirebaseCore) && canImport(FirebaseAuth)
        return configureIfPossible()
        #else
        return false
        #endif
    }

    #if os(iOS) && canImport(FirebaseCore) && canImport(FirebaseAuth)
    private static var configured = false

    @discardableResult
    static func configureIfPossible() -> Bool {
        if configured { return true }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return false }
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        configured = FirebaseApp.app() != nil
        return configured
    }

    /// Sends the SMS and returns a verification ID to pair with the code.
    static func sendCode(to phoneE164: String) async throws -> String {
        guard configureIfPossible() else { throw FirebasePhoneError.notConfigured }
        do {
            return try await PhoneAuthProvider.provider().verifyPhoneNumber(phoneE164, uiDelegate: nil)
        } catch {
            throw FirebasePhoneError.failed(error.localizedDescription)
        }
    }

    /// Confirms the code and returns a Firebase ID token for the server.
    static func confirmCode(verificationID: String, code: String) async throws -> String {
        guard configureIfPossible() else { throw FirebasePhoneError.notConfigured }
        let credential = PhoneAuthProvider.provider().credential(withVerificationID: verificationID, verificationCode: code)
        do {
            let result = try await Auth.auth().signIn(with: credential)
            let token = try await result.user.getIDToken()
            try? Auth.auth().signOut()
            return token
        } catch {
            throw FirebasePhoneError.failed(error.localizedDescription)
        }
    }

    static func handleNotification(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard configureIfPossible() else { return false }
        return Auth.auth().canHandleNotification(userInfo)
    }

    static func handleOpenURL(_ url: URL) -> Bool {
        guard configureIfPossible() else { return false }
        return Auth.auth().canHandle(url)
    }

    static func setAPNSToken(_ deviceToken: Data) {
        guard configureIfPossible() else { return }
        #if DEBUG
        Auth.auth().setAPNSToken(deviceToken, type: .sandbox)
        #else
        Auth.auth().setAPNSToken(deviceToken, type: .prod)
        #endif
    }
    #else
    static func sendCode(to phoneE164: String) async throws -> String { throw FirebasePhoneError.notConfigured }
    static func confirmCode(verificationID: String, code: String) async throws -> String { throw FirebasePhoneError.notConfigured }
    static func handleNotification(_ userInfo: [AnyHashable: Any]) -> Bool { false }
    static func handleOpenURL(_ url: URL) -> Bool { false }
    static func setAPNSToken(_ deviceToken: Data) {}
    #endif
}
