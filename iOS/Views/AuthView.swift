import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var model: AppModel
    @State private var phone = ""
    @State private var code = ""
    @State private var awaitingCode = false
    @State private var normalized = ""
    @State private var hintedCode: String?
    @State private var busy = false
    @State private var firebaseVerificationID: String?

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 700
            ScrollView {
                VStack(spacing: 22) {
                    radarMark
                    Text("Quick Walkie Talkie")
                        .font(.largeTitle.weight(.bold))
                    Text("Hold to talk on iPhone, iPad, Apple Watch, and Android")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)

                    VStack(spacing: 14) {
                        SignInWithAppleButton(.signIn) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            Task { await handleAppleButton(result) }
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 16))

                        Button {
                            Task { await model.signInWithGoogle() }
                        } label: {
                            Text("Sign in with Google")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        }

                        if awaitingCode {
                            otpFields
                        } else {
                            phoneFields
                        }
                    }
                    .padding(22)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 28))
                    .frame(maxWidth: wide ? 460 : .infinity)
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
        }
        .task { await model.api.wake() }
    }

    private var radarMark: some View {
        ZStack {
            Circle()
                .stroke(Theme.accent.opacity(0.28), lineWidth: 2)
                .frame(width: 92, height: 92)
            Image(systemName: "mic.fill")
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.accent)
        }
        .padding(.top, 24)
    }

    private var phoneFields: some View {
        VStack(spacing: 12) {
            TextField("Phone number", text: $phone)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .padding(14)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 14))
            Button(busy ? "Sending…" : "Send code") {
                Task { await requestCode() }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(busy)
        }
    }

    private var otpFields: some View {
        VStack(spacing: 12) {
            Text("Code sent to \(PhoneNumber.pretty(normalized))")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            TextField("6-digit code", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .padding(14)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 14))
            if let hintedCode {
                Text("Dev code \(hintedCode)")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }
            Button(busy ? "Verifying…" : "Verify") {
                Task { await verify() }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(busy)
            Button("Use a different number") {
                awaitingCode = false
                code = ""
                firebaseVerificationID = nil
            }
            .foregroundStyle(Theme.muted)
        }
    }

    private func requestCode() async {
        guard let e164 = PhoneNumber.toE164(phone) else {
            model.errorMessage = "Enter a valid phone number."
            return
        }
        busy = true
        defer { busy = false }
        do {
            await model.api.wake()
            normalized = e164
            if FirebasePhoneAuth.isAvailable && !PhoneNumber.isReviewNumber(e164) {
                firebaseVerificationID = try await FirebasePhoneAuth.sendCode(to: e164)
                hintedCode = nil
            } else {
                firebaseVerificationID = nil
                await model.api.wake()
                let response = try await model.api.requestOTP(phone: e164)
                normalized = response.phone
                hintedCode = response.devCode
            }
            awaitingCode = true
            Haptics.click()
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }

    private func verify() async {
        guard code.filter(\.isNumber).count == 6 else {
            model.errorMessage = "Enter the 6-digit code."
            return
        }
        busy = true
        defer { busy = false }
        do {
            let digits = code.filter(\.isNumber)
            let response: AuthResponse
            if let verificationID = firebaseVerificationID {
                let idToken = try await FirebasePhoneAuth.confirmCode(verificationID: verificationID, code: digits)
                response = try await model.api.signInFirebase(idToken: idToken)
            } else {
                response = try await model.api.verifyOTP(phone: normalized, code: digits)
            }
            await model.completeSignIn(response)
        } catch {
            model.errorMessage = error.localizedDescription
            Haptics.failure()
        }
    }

    private func handleAppleButton(_ result: Result<ASAuthorization, Error>) async {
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

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16))
    }
}
