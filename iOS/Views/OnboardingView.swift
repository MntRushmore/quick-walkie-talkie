import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Welcome")
                .font(.largeTitle.weight(.bold))
            Text("Quick Walkie Talkie is hold-to-talk. Pick a friend, hold the button, and release to send.")
                .foregroundStyle(Theme.muted)
            feature("Invite from Contacts", "Pick a person, send the invite, then text them the download link. They must Accept before audio can flow.")
            feature("Missed walkies stay playable", "If they talk while you are away, you get a notification and can replay the clip from history.")
            feature("Mute or nickname anyone", "Open a contact to mute notifications, set a nickname, or make them your favorite.")
            Spacer()
            Button("Start talking") {
                model.finishOnboarding()
            }
            .buttonStyle(AccentButtonStyle())
        }
        .padding(28)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private func feature(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
    }
}
