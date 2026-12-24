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
    @FocusState private var focusedField: Field?

    private enum Field { case phone, code }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 700
            ScrollView {
                VStack(spacing: compact ? 16 : 24) {
                    header(compact: compact)
                    signInCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, compact ? 16 : 28)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(AppBackground())
        .foregroundStyle(.white)
        .task { await model.api.wake() }
    }

    private func header(compact: Bool) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.12))
                    .frame(width: compact ? 68 : 88, height: compact ? 68 : 88)
                Circle()
                    .stroke(Theme.accent.opacity(0.35), lineWidth: 2)
                    .frame(width: compact ? 68 : 88, height: compact ? 68 : 88)
                Image(systemName: "mic.fill")
                    .font(compact ? .title2.weight(.bold) : .title.weight(.bold))
                    .foregroundStyle(Theme.accent)
            }
            Text("Quick Walkie Talkie")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text("Hold to talk with friends on iPhone, iPad, Apple Watch, and Android")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var signInCard: some View {
        VStack(spacing: 14) {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                Task { await handleAppleButton(result) }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Button {
                focusedField = nil
                Task { await model.signInWithGoogle() }
            } label: {
                HStack(spacing: 10) {
                    Text("G")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Sign in with Google")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                Text("or use your phone")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .fixedSize()
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            }
            .padding(.vertical, 2)

            if awaitingCode {
                otpFields
            } else {
                phoneFields
            }
        }
        .padding(20)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func fieldBackground() -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.background)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private var phoneFields: some View {
        VStack(spacing: 12) {
            TextField("Phone number", text: $phone)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .focused($focusedField, equals: .phone)
                .font(.body)
                .padding(14)
                .background(fieldBackground())
            Button(busy ? "Sending…" : "Send code") {
                focusedField = nil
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
                .multilineTextAlignment(.center)
            TextField("6-digit code", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focusedField, equals: .code)
                .font(.title3.monospacedDigit())
                .multilineTextAlignment(.center)
                .padding(14)
                .background(fieldBackground())
            if let hintedCode {
                Text("Dev code \(hintedCode)")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }
            Button(busy ? "Verifying…" : "Verify") {
                focusedField = nil
                Task { await verify() }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(busy)
            Button("Use a different number") {
                awaitingCode = false
                code = ""
                firebaseVerificationID = nil
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .padding(.vertical, 4)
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
            .background(Theme.accent.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
