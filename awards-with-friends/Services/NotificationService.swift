import UIKit
import UserNotifications
import FirebaseAuth
import FirebaseMessaging

final class NotificationService {
    static let shared = NotificationService()

    private init() {}

    func requestPermissionIfNeeded() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()

        switch settings.authorizationStatus {
        case .notDetermined:
            // Never asked - request permission
            _ = await requestPermission()
        case .authorized, .provisional, .ephemeral:
            // Already authorized - just register for remote notifications
            await MainActor.run {
                UIApplication.shared.registerForRemoteNotifications()
            }
        case .denied:
            // User denied - don't ask again
            break
        @unknown default:
            break
        }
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
        // token() fails until APNs has handed over a device token. The Messaging delegate
        // uploads the token once that happens, so there is nothing to do here in that case.
        guard let token = await getCurrentToken() else { return }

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
