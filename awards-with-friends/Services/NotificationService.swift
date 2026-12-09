import UIKit
import UserNotifications
import FirebaseAuth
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

    /// Sends this device's FCM token to the signed-in account.
    ///
    /// Call after sign-in. The Messaging delegate only fires when a token is issued or rotates,
    /// which can happen while nobody is signed in, so without this a user who signs in (or
    /// switches account) during a launch would get no pushes until the next launch.
    func syncTokenWithServer() async {
        guard Auth.auth().currentUser != nil else { return }
        // token() fails until APNs has handed over a device token this launch, and when that
        // token arrives the SDK only calls the Messaging delegate if it has to fetch a new FCM
        // token. With a cached token (kept in the keychain across sign-out and reinstall) it stays
        // silent, so the cached token is the fallback here. AppDelegate also calls this once the
        // APNs token arrives.
        let fetched = await getCurrentToken()
        guard let token = fetched ?? Messaging.messaging().fcmToken else { return }

        do {
            try await CloudFunctionsService.shared.updateFcmToken(token)
        } catch {
            print("Failed to update FCM token: \(error.localizedDescription)")
        }
    }

    /// Detaches this device from the signed-in account, so its pushes stop arriving here.
    ///
    /// Call before signing out, while the user is still signed in. It never throws and the
    /// server call times out after a few seconds, so sign-out always goes ahead (offline, or a
    /// backend that does not have removeFcmToken yet).
    func unregisterDeviceBeforeSignOut() async {
        guard Auth.auth().currentUser != nil,
              let token = Messaging.messaging().fcmToken else { return }

        do {
            try await CloudFunctionsService.shared.removeFcmToken(token)
        } catch {
            print("Failed to remove FCM token: \(error.localizedDescription)")
            // Only when the removal failed: retire the token, so sends to it start failing and
            // the backend drops it. A removed token is kept, because the next sign-in may
            // upload it before a deletion would land, leaving that account with a dead token.
            Task {
                try? await Messaging.messaging().deleteToken()
            }
        }
    }
}

// MARK: - Notification taps

/// Where a tapped push notification takes the user.
enum PushRoute: Equatable {
    case competition(id: String)
    case ceremony(id: String)

    /// Reads the route from a notification's data payload.
    /// player_joined carries competitionId; new_ceremony and voting_locked carry ceremonyId.
    init?(userInfo: [AnyHashable: Any]) {
        if let id = userInfo["competitionId"] as? String, !id.isEmpty {
            self = .competition(id: id)
        } else if let id = userInfo["ceremonyId"] as? String, !id.isEmpty {
            self = .ceremony(id: id)
        } else {
            return nil
        }
    }
}

/// Holds the route from a tapped notification until the signed-in screens can show it.
///
/// A tap can arrive before those screens exist (cold start, or auth still loading), so the
/// route waits here. The screen that opens it sets `pendingRoute` back to nil.
@Observable
final class NotificationRouter {
    static let shared = NotificationRouter()

    var pendingRoute: PushRoute?

    private init() {}
}
