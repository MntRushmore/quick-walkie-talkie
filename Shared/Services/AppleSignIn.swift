import AuthenticationServices
import CryptoKit
import Foundation
#if os(iOS)
import UIKit
#elseif os(watchOS)
import WatchKit
#endif

struct AppleSignInResult {
    let identityToken: String
    let fullName: String?
    let nonce: String
}

enum AppleSignInError: LocalizedError {
    case missingToken
    case cancelled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Apple sign-in did not return a token."
        case .cancelled:
            return "Apple sign-in was cancelled."
        case .failed(let message):
            return message
        }
    }
}

@MainActor
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate {
    private var continuation: CheckedContinuation<AppleSignInResult, Error>?
    private var rawNonce = ""

    func signIn() async throws -> AppleSignInResult {
        rawNonce = Self.randomNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(rawNonce)

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            #if os(iOS)
            controller.presentationContextProvider = self
            #endif
            controller.performRequests()
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let token = String(data: tokenData, encoding: .utf8) else {
            continuation?.resume(throwing: AppleSignInError.missingToken)
            continuation = nil
            return
        }
        let name = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0 }
            .joined(separator: " ")
        continuation?.resume(returning: AppleSignInResult(identityToken: token, fullName: name.isEmpty ? nil : name, nonce: rawNonce))
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let nsError = error as NSError
        if nsError.domain == ASAuthorizationError.errorDomain, nsError.code == ASAuthorizationError.canceled.rawValue {
            continuation?.resume(throwing: AppleSignInError.cancelled)
        } else {
            continuation?.resume(throwing: AppleSignInError.failed(Self.message(for: error)))
        }
        continuation = nil
    }

    static func message(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == ASAuthorizationError.errorDomain {
            switch nsError.code {
            case ASAuthorizationError.canceled.rawValue:
                return "Apple sign-in was cancelled."
            case ASAuthorizationError.unknown.rawValue, ASAuthorizationError.failed.rawValue:
                return "Sign in with Apple failed. Confirm the Sign in with Apple capability is enabled for this App ID, then try again."
            case ASAuthorizationError.invalidResponse.rawValue:
                return "Apple returned an invalid sign-in response."
            case ASAuthorizationError.notHandled.rawValue:
                return "Sign in with Apple could not be handled on this device."
            default:
                break
            }
        }
        return error.localizedDescription
    }

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        for _ in 0..<length {
            result.append(charset.randomElement()!)
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

#if os(iOS)
extension AppleSignInCoordinator: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first {
            return window
        }
        return ASPresentationAnchor()
    }
}
#endif
