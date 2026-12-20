import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPhone = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    Text("Quick Walkie Talkie")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("Hold to talk on Apple Watch")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)

                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName]
                    } onCompletion: { result in
                        Task { await handleApple(result) }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    Button("Sign in with Phone") {
                        Haptics.click()
                        showPhone = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .foregroundStyle(.black)
                }
                .padding(.horizontal, 4)
            }
            .navigationDestination(isPresented: $showPhone) {
                PhoneAuthView(mode: .signIn)
            }
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                model.errorMessage = "Apple sign-in did not return a token."
                return
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            do {
                let response = try await model.api.signInApple(identityToken: token, fullName: name)
                await model.completeSignIn(response)
            } catch {
                model.errorMessage = error.localizedDescription
            }
        case .failure:
            model.errorMessage = "Apple sign-in was cancelled."
        }
    }
}

enum PhoneAuthMode {
    case signIn
    case link
}

struct PhoneAuthView: View {
    @EnvironmentObject private var model: AppModel
    let mode: PhoneAuthMode
    @State private var phone = ""
    @State private var goOTP = false
    @State private var normalized = ""
    @State private var devCode: String?

    var body: some View {
        PhoneKeypadView(title: mode == .signIn ? "Phone" : "Link Phone", value: $phone, maxDigits: 15) {
            Task { await requestCode() }
        }
        .navigationDestination(isPresented: $goOTP) {
            OTPView(phone: normalized, mode: mode, hintedCode: devCode)
        }
    }

    private func requestCode() async {
        guard let e164 = PhoneNumber.toE164(phone) else {
            model.errorMessage = "Enter a valid phone number."
            return
        }
        do {
            let response: OTPResponse
            if mode == .signIn {
                response = try await model.api.requestOTP(phone: e164)
            } else {
                response = try await model.api.requestLinkPhone(phone: e164)
            }
            normalized = response.phone
            devCode = response.devCode
            goOTP = true
            Haptics.click()
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}
