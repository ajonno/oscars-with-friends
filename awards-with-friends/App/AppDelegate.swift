import UIKit
import FirebaseAuth
import FirebaseMessaging
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Set up push notifications
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self

        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Messaging.messaging().apnsToken = deviceToken
        // If the FCM token is already cached, setting the APNs token does not call the Messaging
        // delegate, so upload it here. This covers signing in on a launch that started signed out
        // and turning notifications on later. No-op when signed out.
        Task {
            await NotificationService.shared.syncTokenWithServer()
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("Failed to register for remote notifications: \(error)")
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension AppDelegate: UNUserNotificationCenterDelegate {
    /// How a push that arrives while the app is open is shown: as a banner, and also kept in
    /// Notification Center (`.list`) so it isn't lost if the banner is missed.
    static let foregroundPresentationOptions: UNNotificationPresentationOptions = [.banner, .list, .sound, .badge]

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(Self.foregroundPresentationOptions)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        // The signed-in screens pick this up and open the competition or ceremony.
        if let route = PushRoute(userInfo: userInfo) {
            NotificationRouter.shared.pendingRoute = route
        }
        completionHandler()
    }
}

// MARK: - MessagingDelegate
extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        // Signed out: nothing to attach the token to. MainTabView uploads it after sign-in.
        guard let token = fcmToken, Auth.auth().currentUser != nil else { return }

        // Update token in Firestore via Cloud Function
        Task {
            do {
                try await CloudFunctionsService.shared.updateFcmToken(token)
            } catch {
                print("Failed to update FCM token: \(error)")
            }
        }
    }
}
