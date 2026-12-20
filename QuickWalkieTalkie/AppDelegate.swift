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

    nonisolated func didReceiveRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> WKBackgroundFetchResult {
        let clipId = userInfo["clipId"] as? String
        let fromUserId = userInfo["fromUserId"] as? String ?? ""
        await MainActor.run {
            AppDelegate.model?.handlePush(clipId: clipId, fromUserId: fromUserId)
        }
        return .newData
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let userInfo = notification.request.content.userInfo
        let clipId = userInfo["clipId"] as? String
        let fromUserId = userInfo["fromUserId"] as? String ?? ""
        await MainActor.run {
            AppDelegate.model?.handlePush(clipId: clipId, fromUserId: fromUserId)
        }
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        let clipId = userInfo["clipId"] as? String
        let fromUserId = userInfo["fromUserId"] as? String ?? ""
        await MainActor.run {
            AppDelegate.model?.handlePush(clipId: clipId, fromUserId: fromUserId)
        }
    }
}
