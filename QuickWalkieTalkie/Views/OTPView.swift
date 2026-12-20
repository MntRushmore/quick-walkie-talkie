import SwiftUI

struct OTPView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let phone: String
    let mode: PhoneAuthMode
    var hintedCode: String?
    @State private var code = ""

    var body: some View {
        VStack(spacing: 6) {
            Text("Enter code")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            Text(code.isEmpty ? "••••••" : code)
                .font(.title3.monospacedDigit())
            if let hintedCode {
                Text("Dev code \(hintedCode)")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
            }
            PhoneKeypadView(title: PhoneNumber.pretty(phone), value: $code, maxDigits: 6, confirmTitle: "Verify") {
                Task { await verify() }
            }
        }
    }

    private func verify() async {
        guard code.count == 6 else {
            model.errorMessage = "Enter the 6-digit code."
            return
        }
        do {
            if mode == .signIn {
                let response = try await model.api.verifyOTP(phone: phone, code: code)
                await model.completeSignIn(response)
            } else {
                model.user = try await model.api.verifyLinkPhone(phone: phone, code: code)
                await model.refreshAll()
                Haptics.success()
                dismiss()
            }
        } catch {
            model.errorMessage = error.localizedDescription
            Haptics.failure()
        }
    }
}
