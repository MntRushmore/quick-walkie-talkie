import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPhone = false

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
              let compact = geo.size.height < 170
              ScrollView {
                VStack(spacing: compact ? 4 : 6) {
                    if !compact {
                        ZStack {
                            Circle()
                                .fill(Theme.accent.opacity(0.14))
                                .frame(width: 32, height: 32)
                            Image(systemName: "mic.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text("Quick Walkie Talkie")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                        .lineLimit(compact ? 1 : 2)
                    Text("Hold to talk on Apple Watch")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)

                    SignInWithAppleButton(.signIn) { request in
                        request.requestedScopes = [.fullName, .email]
                    } onCompletion: { result in
                        Task { await handleApple(result) }
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: compact ? 34 : 38)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 2)

                    Button {
                        Haptics.click()
                        showPhone = true
                    } label: {
                        Label("Phone number", systemImage: "phone.fill")
                            .font((compact ? Font.footnote : Font.body).weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: compact ? 20 : 24)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(Theme.accent)
                    .foregroundStyle(.black)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
              }
            }
            .navigationDestination(isPresented: $showPhone) {
                PhoneAuthView(mode: .signIn)
            }
        }
        .task {
            await model.api.wake()
            #if DEBUG && targetEnvironment(simulator)
            if ScreenshotMode.screen == "phone" { showPhone = true }
            #endif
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
                await model.api.wake()
                let response = try await model.api.signInApple(identityToken: token, fullName: name, nonce: nil)
                await model.completeSignIn(response)
            } catch {
                model.errorMessage = error.localizedDescription
            }
        case .failure(let error):
            let message = AppleSignInCoordinator.message(for: error)
            if message != "Apple sign-in was cancelled." {
                model.errorMessage = message
            }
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
            await model.api.wake()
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
