import Foundation

/// Simulator-only helper for taking App Store / layout screenshots.
/// Enabled only in Debug simulator builds when launched with SIMCTL_CHILD_QWT_SCREEN=<screen>.
/// Never active in Release (TestFlight / App Store) builds.
@MainActor
enum ScreenshotMode {
    static var screen: String? {
        #if DEBUG && targetEnvironment(simulator)
        let value = ProcessInfo.processInfo.environment["QWT_SCREEN"] ?? ""
        return value.isEmpty ? nil : value
        #else
        return nil
        #endif
    }

    static var isActive: Bool { screen != nil }

    static func prepare(_ model: AppModel) async {
        guard let screen else { return }
        if screen == "signin" || screen == "phone" {
            KeychainStore.clear()
            model.api.token = nil
            model.user = nil
            return
        }
        AppSettings.didOnboard = screen != "onboarding"
        model.showOnboarding = screen == "onboarding"
        do {
            _ = try await model.api.requestOTP(phone: "+15550100100")
            let response = try await model.api.verifyOTP(phone: "+15550100100", code: "424242")
            model.api.token = response.token
            model.user = response.user
        } catch {
            model.user = UserProfile(id: "demo", displayName: "Rushil", phone: "+15550100100", hasApple: true, needsPhone: false)
            model.api.token = "screenshot"
        }
        if screen != "empty" {
            model.contacts = sampleContacts
            model.selectedContactID = "c1"
        }
        model.isRealtimeConnected = true
    }

    static let sampleContacts: [Contact] = [
        Contact(id: "c1", displayName: "Maya Chen", phone: "+15550100101", online: true, favorite: true),
        Contact(id: "c2", displayName: "Jordan Rivera", phone: "+15550100102", online: false, unreadCount: 2),
        Contact(id: "c3", displayName: "Sam", phone: "+15550100103", online: true),
        Contact(id: "c4", displayName: "Priya Patel", phone: "+15550100104", online: false),
        Contact(id: "c5", displayName: "Alex Kim", phone: "+15550100105", online: true),
    ]
}
