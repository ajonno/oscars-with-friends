import Foundation

/// Runs a sign-out and publishes its progress, so the UI can show "Signing out…" and block the old
/// account while it runs.
///
/// Sign-out first detaches this device's push token (a Cloud Functions call that needs the user's
/// auth, so it has to finish before the local sign-out), then signs out locally. On a cold backend the
/// first step can take several seconds. `isSigningOut` stays true for the whole run and is cleared
/// however it ends: success, error or timeout.
@Observable
final class SignOutCoordinator {
    /// True from the moment the user confirms until the sign-out has finished or failed.
    private(set) var isSigningOut = false
    /// Set when the local sign-out failed; the user is still signed in. Cleared by the next attempt.
    var errorMessage: String?

    @ObservationIgnored private let unregisterDevice: () async -> Void
    @ObservationIgnored private let signOutLocally: () throws -> Void
    @ObservationIgnored private let deviceStepLimit: Duration

    /// - Parameters:
    ///   - deviceStepLimit: The longest the sign-out waits for `unregisterDevice`. The removal call has its
    ///     own 5 s timeout; this is the backstop for anything before it (an ID-token refresh, say), so the
    ///     user is never left waiting. If it passes, the local sign-out goes ahead and the device step
    ///     carries on in the background.
    ///   - unregisterDevice: Detaches this device's push token from the signed-in account. Must not throw.
    ///   - signOutLocally: Signs out of Firebase Auth and Google.
    init(
        deviceStepLimit: Duration = .seconds(6),
        unregisterDevice: @escaping () async -> Void,
        signOutLocally: @escaping () throws -> Void
    ) {
        self.deviceStepLimit = deviceStepLimit
        self.unregisterDevice = unregisterDevice
        self.signOutLocally = signOutLocally
    }

    /// Signs out. A call made while a sign-out is already running (a second tap) does nothing and
    /// returns false.
    @discardableResult
    func signOut() async -> Bool {
        guard !isSigningOut else { return false }
        isSigningOut = true
        errorMessage = nil
        defer { isSigningOut = false }

        await Self.wait(atMost: deviceStepLimit, for: unregisterDevice)

        do {
            try signOutLocally()
        } catch {
            errorMessage = error.localizedDescription
        }
        return true
    }

    /// Waits for `work` or for `limit` to pass, whichever comes first. `work` is not cancelled when the
    /// limit passes; it is left to finish on its own, so a slow token removal can still complete.
    static func wait(atMost limit: Duration, for work: @escaping () async -> Void) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let gate = ResumeOnce(continuation)
            let timer = Task { @MainActor in
                try? await Task.sleep(for: limit)
                gate.resume()
            }
            Task { @MainActor in
                await work()
                timer.cancel()
                gate.resume()
            }
        }
    }
}

/// Resumes a continuation the first time `resume()` is called and ignores later calls.
private final class ResumeOnce {
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}
