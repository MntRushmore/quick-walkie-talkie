import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Welcome")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)
                Text("Quick Walkie Talkie is hold-to-talk. Pick a friend, hold the button, and release to send.")
                    .foregroundStyle(Theme.muted)
                feature("person.crop.circle.badge.plus", "Invite from Contacts", "Pick a person, send the invite, then text them the download link. They must Accept before audio can flow.")
                feature("waveform.badge.exclamationmark", "Missed walkies stay playable", "If they talk while you are away, you get a notification and can replay the clip from history.")
                feature("bell.slash", "Mute or nickname anyone", "Open a contact to mute notifications, set a nickname, or make them your favorite.")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Start talking") {
                model.finishOnboarding()
            }
            .buttonStyle(AccentButtonStyle())
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Theme.background.opacity(0.95))
        }
        .background(AppBackground())
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline).foregroundStyle(.white)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
