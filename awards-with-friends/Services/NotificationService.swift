import UIKit
import UserNotifications
import FirebaseMessaging

final class NotificationService {
    static let shared = NotificationService()

    private init() {}

    /// Current system authorization status. The branded prompt (`NotificationPromptCoordinator`) only
    /// appears while this is `.notDetermined`; the system alert itself is shown by `requestPermission()`.
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Re-registers with APNs so Firebase Messaging receives a fresh token. Call on every signed-in
    /// launch once permission is granted.
    func registerForRemoteNotifications() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func requestPermission() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .badge, .sound]
            )

            if granted {
                await MainActor.run {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }

            return granted
        } catch {
            print("Failed to request notification permission: \(error)")
            return false
        }
    }

    func getCurrentToken() async -> String? {
        try? await Messaging.messaging().token()
    }
}
