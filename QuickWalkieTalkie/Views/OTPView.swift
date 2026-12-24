import SwiftUI

struct OTPView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let phone: String
    let mode: PhoneAuthMode
    var hintedCode: String?
    @State private var code = ""

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Text(code.isEmpty ? "••••••" : code)
                    .font(.headline.monospacedDigit())
                    .lineLimit(1)
                if let hintedCode {
                    Text("Dev \(hintedCode)")
                        .font(.caption2)
                        .foregroundStyle(Theme.warning)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
            PhoneKeypadView(title: "Code", value: $code, maxDigits: 6, confirmTitle: "Verify") {
                Task { await verify() }
            }
        }
        .navigationTitle("Enter code")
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
