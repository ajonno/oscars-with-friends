import Foundation
import UserNotifications

/// Decides whether the branded notification pre-permission screen should be shown before the system
/// permission alert. This comment is the documented design decision for that screen.
///
/// Rules:
/// - The screen is only offered while the system authorization status is `.notDetermined`. `.authorized`,
///   `.provisional` and `.ephemeral` count as granted, and `.denied` means the user already said no in the
///   system alert. In all of those cases the screen is never shown, so there is no nagging after a denial.
/// - "Not now" snoozes the screen for 7 days.
/// - After 3 "Not now" taps in total it is never shown again.
/// - If the stored dismissal date is in the future (the device clock moved backwards), the snooze is
///   treated as expired.
nonisolated enum NotificationPromptPolicy {
    /// How long "Not now" hides the screen.
    static let snoozeInterval: TimeInterval = 7 * 24 * 60 * 60
    /// After this many "Not now" taps the screen is never shown again.
    static let maxDismissals = 3

    /// Returns whether the pre-permission screen should be shown right now.
    static func shouldShow(
        status: UNAuthorizationStatus,
        lastDismissedAt: Date?,
        dismissCount: Int,
        now: Date
    ) -> Bool {
        if status != .notDetermined {
            return false
        }
        if dismissCount >= maxDismissals {
            return false
        }
        guard let lastDismissedAt else {
            return true
        }
        if lastDismissedAt > now {
            // The device clock moved backwards, so treat the snooze as expired.
            return true
        }
        return now.timeIntervalSince(lastDismissedAt) >= snoozeInterval
    }
}

/// Persists the user's "Not now" choices in UserDefaults (per device, because notification permission is per device).
nonisolated final class NotificationPromptStore {
    /// Seconds since 1970 of the latest "Not now", stored as a Double. A value <= 0 means "never dismissed",
    /// so launching with `-notificationPrompt.lastDismissedAt 0` re-arms the screen for testing.
    static let lastDismissedAtKey = "notificationPrompt.lastDismissedAt"
    /// Number of "Not now" taps so far, stored as an Int.
    static let dismissCountKey = "notificationPrompt.dismissCount"

    private let defaults: UserDefaults

    /// Creates a store backed by the given defaults (the standard defaults unless told otherwise).
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// nil when the key is missing or the stored value is <= 0.
    var lastDismissedAt: Date? {
        guard defaults.object(forKey: Self.lastDismissedAtKey) != nil else {
            return nil
        }
        let value = defaults.double(forKey: Self.lastDismissedAtKey)
        if value <= 0 {
            return nil
        }
        return Date(timeIntervalSince1970: value)
    }

    /// Number of "Not now" taps so far. Never negative.
    var dismissCount: Int {
        max(0, defaults.integer(forKey: Self.dismissCountKey))
    }

    /// Records a "Not now" at the given date and increments the dismiss count.
    func recordDismissal(at date: Date) {
        defaults.set(date.timeIntervalSince1970, forKey: Self.lastDismissedAtKey)
        defaults.set(dismissCount + 1, forKey: Self.dismissCountKey)
    }

    /// Removes both stored keys, re-arming the screen.
    func reset() {
        defaults.removeObject(forKey: Self.lastDismissedAtKey)
        defaults.removeObject(forKey: Self.dismissCountKey)
    }

    /// Whether the pre-permission screen should be shown, using the stored dismissal state.
    func shouldShow(status: UNAuthorizationStatus, now: Date) -> Bool {
        NotificationPromptPolicy.shouldShow(
            status: status,
            lastDismissedAt: lastDismissedAt,
            dismissCount: dismissCount,
            now: now
        )
    }
}
