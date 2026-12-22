import Foundation

enum AppSettings {
    private static let soundKey = "qwt.soundEnabled"
    private static let hapticsKey = "qwt.hapticsEnabled"
    private static let onboardingKey = "qwt.didOnboard"
    private static let favoriteKey = "qwt.favoriteContact"

    static var soundEnabled: Bool {
        get { UserDefaults.standard.object(forKey: soundKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: soundKey) }
    }

    static var hapticsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: hapticsKey) }
    }

    static var didOnboard: Bool {
        get { UserDefaults.standard.bool(forKey: onboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: onboardingKey) }
    }

    static var favoriteContactID: String? {
        get { UserDefaults.standard.string(forKey: favoriteKey) }
        set { UserDefaults.standard.set(newValue, forKey: favoriteKey) }
    }
}

enum InviteCopy {
    static let appStoreURL = "https://apps.apple.com/app/id6849696694"
    static let playStoreURL = "https://play.google.com/store/apps/details?id=com.rushilchopra.quickwalkietalkie"

    static func message(from name: String?) -> String {
        let who = (name?.isEmpty == false) ? name! : "A friend"
        return "\(who) invited you to Quick Walkie Talkie. Download the app, sign in with this phone number, and tap Accept before we can talk.\n\niPhone, iPad, Apple Watch: \(appStoreURL)\nAndroid: \(playStoreURL)"
    }
}
