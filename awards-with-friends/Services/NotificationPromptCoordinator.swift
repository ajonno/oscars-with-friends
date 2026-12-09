import Foundation
import Observation
import UserNotifications

/// Drives the branded "Turn on notifications" screen shown after sign-in.
///
/// Flow: `evaluate()` reads the system status once per signed-in session. If already granted it re-registers
/// for remote notifications (keeps the FCM token fresh). If `.notDetermined` and the snooze policy allows,
/// it marks the prompt eligible; the view then calls `presentIfEligible()` once nothing else (such as an
/// app-update prompt) is on screen. Only the two buttons record a choice; the sheet cannot be swiped away,
/// and a sheet torn down without a choice (e.g. view teardown) records nothing, so it is offered again next launch.
@MainActor
@Observable
final class NotificationPromptCoordinator {
    /// True once evaluate() decided the screen should be offered this session. Cleared by either button.
    private(set) var isEligible = false
    /// Drives the sheet's `isPresented`.
    var isPresented = false
    /// True while the system permission alert is on screen; the view disables its buttons meanwhile.
    private(set) var isRequesting = false

    private let store: NotificationPromptStore
    private let service: NotificationService
    private let now: () -> Date

    init(
        store: NotificationPromptStore = NotificationPromptStore(),
        service: NotificationService? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.store = store
        // Default resolved here, not in the signature: default arguments are evaluated nonisolated.
        self.service = service ?? .shared
        self.now = now
    }

    /// Reads the system permission status once per signed-in session and decides whether the screen is eligible.
    func evaluate() async {
        let status = await service.authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            service.registerForRemoteNotifications()
            isEligible = false
        case .notDetermined:
            isEligible = store.shouldShow(status: status, now: now())
        case .denied:
            isEligible = false
        @unknown default:
            isEligible = false
        }
    }

    /// Opens the screen if evaluate() made it eligible and it is not already showing.
    func presentIfEligible() {
        guard isEligible, !isPresented else { return }
        isPresented = true
    }

    /// Requests system notification permission, then closes the screen.
    ///
    /// Whether the user taps Allow or Don't Allow in the system alert, the branded screen closes; the system now
    /// remembers the answer, so the status is no longer `.notDetermined` and the screen never returns.
    func turnOn() async {
        guard !isRequesting else { return }
        isRequesting = true
        _ = await service.requestPermission()
        isRequesting = false
        isEligible = false
        isPresented = false
    }

    /// Records the snooze (see NotificationPromptPolicy) and closes the screen.
    func notNow() {
        guard !isRequesting else { return }
        store.recordDismissal(at: now())
        isEligible = false
        isPresented = false
    }
}
