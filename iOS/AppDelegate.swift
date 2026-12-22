import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static weak var model: AppModel?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in
            await AppDelegate.model?.registerPushToken(token)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Simulator and unsigned builds often cannot register; polling still delivers clips and invites.
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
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
