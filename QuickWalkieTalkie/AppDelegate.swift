import UserNotifications
import WatchKit

final class AppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    static weak var model: AppModel?

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
    }

    func didRegisterForRemoteNotifications(withDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            await AppDelegate.model?.registerPushToken(token)
        }
    }

    func didFailToRegisterForRemoteNotificationsWithError(_ error: Error) {
        // Simulator and unsigned builds often cannot register; the app still works in-session.
    }

    func didReceiveRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> WKBackgroundFetchResult {
        await MainActor.run {
            AppDelegate.model?.handlePush(userInfo)
        }
        return .newData
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        await MainActor.run {
            AppDelegate.model?.handlePush(notification.request.content.userInfo)
        }
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run {
            AppDelegate.model?.handlePush(response.notification.request.content.userInfo)
        }
    }
}
