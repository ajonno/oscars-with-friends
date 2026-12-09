import UserNotifications

/// State of the Notifications row on the Profile screen.
///
/// This row is the way back to notifications after "Not now" on the branded prompt: iOS has no
/// Notifications switch in Settings for an app until the app has asked once, so without it a user who
/// dismissed the prompt (up to three times) had no route to turn notifications on.
///
/// - `.notAsked` (`.notDetermined`): "Turn on notifications"; tapping runs the real system request
///   directly, ignoring the prompt's snooze and dismissal limit, because the user asked explicitly.
/// - `.off` (`.denied`): "Notifications" / "Off" with a hint; tapping opens the app's notification settings.
/// - `.on` (`.authorized`, `.provisional`, `.ephemeral`): "Notifications" / "On"; tapping opens the same
///   settings page so the user can turn them off.
///
/// Unknown future statuses map to `.off`, whose action (open Settings) is safe whatever the status means.
/// Copy is shared with Android; change both together.
nonisolated enum NotificationRowState: Equatable {
    case notAsked
    case off
    case on

    enum Action: Equatable {
        case requestPermission
        case openSettings
    }

    init(status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notAsked
        case .denied:
            self = .off
        case .authorized, .provisional, .ephemeral:
            self = .on
        @unknown default:
            self = .off
        }
    }

    var title: String {
        switch self {
        case .notAsked: return "Turn on notifications"
        case .off, .on: return "Notifications"
        }
    }

    /// Trailing value, like the other Profile rows. Nil when the title itself is the call to action.
    var value: String? {
        switch self {
        case .notAsked: return nil
        case .off: return "Off"
        case .on: return "On"
        }
    }

    /// Short secondary line under the title.
    var hint: String? {
        switch self {
        case .off: return "Turned off in Settings. Tap to change."
        case .notAsked, .on: return nil
        }
    }

    var action: Action {
        switch self {
        case .notAsked: return .requestPermission
        case .off, .on: return .openSettings
        }
    }
}
