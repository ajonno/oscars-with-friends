import XCTest
@testable import awards_with_friends

@MainActor
final class SignOutCoordinatorTests: XCTestCase {

    private struct SignOutFailure: LocalizedError {
        var errorDescription: String? { "Keychain unavailable" }
    }

    /// Records the order of the two steps and lets a test hold the device step open.
    private final class Steps {
        var log: [String] = []
        var failLocalSignOut = false
        private var release: CheckedContinuation<Void, Never>?
        var holdDeviceStep = false

        func unregisterDevice() async {
            log.append("unregister")
            if holdDeviceStep {
                await withCheckedContinuation { release = $0 }
            }
        }

        func signOutLocally() throws {
            log.append("signOut")
            if failLocalSignOut { throw SignOutFailure() }
        }

        /// Lets a held device step finish.
        func releaseDeviceStep() {
            release?.resume()
            release = nil
        }

        var isDeviceStepHeld: Bool { release != nil }
    }

    private func makeCoordinator(
        _ steps: Steps,
        limit: Duration = .seconds(6)
    ) -> SignOutCoordinator {
        SignOutCoordinator(
            deviceStepLimit: limit,
            unregisterDevice: { await steps.unregisterDevice() },
            signOutLocally: { try steps.signOutLocally() }
        )
    }

    /// Yields until `condition` holds, failing after `timeout`.
    private func waitUntil(
        timeout: Duration = .seconds(2),
        _ condition: () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition() {
            if clock.now >= deadline {
                XCTFail("Timed out waiting for condition", file: file, line: line)
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    // MARK: - Success

    func testSuccessDetachesTokenBeforeSigningOutAndClearsState() async {
        let steps = Steps()
        let coordinator = makeCoordinator(steps)

        let ran = await coordinator.signOut()

        XCTAssertTrue(ran)
        XCTAssertEqual(steps.log, ["unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
        XCTAssertNil(coordinator.errorMessage)
    }

    func testIsSigningOutStaysTrueUntilTheDeviceStepFinishes() async {
        let steps = Steps()
        steps.holdDeviceStep = true
        let coordinator = makeCoordinator(steps)

        let task = Task { await coordinator.signOut() }
        await waitUntil { steps.isDeviceStepHeld }

        XCTAssertTrue(coordinator.isSigningOut)
        XCTAssertEqual(steps.log, ["unregister"], "local sign-out must wait for the token removal")

        steps.releaseDeviceStep()
        let ran = await task.value

        XCTAssertTrue(ran)
        XCTAssertEqual(steps.log, ["unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
    }

    // MARK: - Error

    func testLocalSignOutErrorIsReportedAndStateCleared() async {
        let steps = Steps()
        steps.failLocalSignOut = true
        let coordinator = makeCoordinator(steps)

        await coordinator.signOut()

        XCTAssertEqual(steps.log, ["unregister", "signOut"])
        XCTAssertEqual(coordinator.errorMessage, "Keychain unavailable")
        XCTAssertFalse(coordinator.isSigningOut)
    }

    func testNextAttemptClearsThePreviousError() async {
        let steps = Steps()
        steps.failLocalSignOut = true
        let coordinator = makeCoordinator(steps)
        await coordinator.signOut()
        XCTAssertNotNil(coordinator.errorMessage)

        steps.failLocalSignOut = false
        await coordinator.signOut()

        XCTAssertNil(coordinator.errorMessage)
        XCTAssertFalse(coordinator.isSigningOut)
    }

    // MARK: - Timeout

    func testSlowDeviceStepIsCappedAndSignOutStillHappens() async {
        let steps = Steps()
        steps.holdDeviceStep = true  // never released before the limit
        let coordinator = makeCoordinator(steps, limit: .milliseconds(100))

        let clock = ContinuousClock()
        let start = clock.now
        let ran = await coordinator.signOut()
        let elapsed = clock.now - start

        XCTAssertTrue(ran)
        XCTAssertEqual(steps.log, ["unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
        XCTAssertNil(coordinator.errorMessage)
        XCTAssertLessThan(elapsed, .seconds(2))

        // The held step is left to finish on its own; let it go so nothing leaks.
        steps.releaseDeviceStep()
    }

    func testWaitAtMostReturnsAsSoonAsWorkFinishes() async {
        let clock = ContinuousClock()
        let start = clock.now
        var finished = false

        await SignOutCoordinator.wait(atMost: .seconds(5)) { finished = true }

        XCTAssertTrue(finished)
        XCTAssertLessThan(clock.now - start, .seconds(1))
    }

    // MARK: - Double tap

    func testSecondTapWhileSigningOutIsIgnored() async {
        let steps = Steps()
        steps.holdDeviceStep = true
        let coordinator = makeCoordinator(steps)

        let first = Task { await coordinator.signOut() }
        await waitUntil { steps.isDeviceStepHeld }

        let second = await coordinator.signOut()
        XCTAssertFalse(second)
        XCTAssertEqual(steps.log, ["unregister"], "a second tap must not start another sign-out")
        XCTAssertTrue(coordinator.isSigningOut)

        steps.releaseDeviceStep()
        let firstRan = await first.value

        XCTAssertTrue(firstRan)
        XCTAssertEqual(steps.log, ["unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
    }

    // MARK: - Sign out, sign in, sign out again

    func testCanSignOutAgainAfterSigningBackIn() async {
        let steps = Steps()
        let coordinator = makeCoordinator(steps)

        let first = await coordinator.signOut()
        // (The user signs in again here; the coordinator keeps no per-account state.)
        let second = await coordinator.signOut()

        XCTAssertTrue(first)
        XCTAssertTrue(second)

        XCTAssertEqual(steps.log, ["unregister", "signOut", "unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
        XCTAssertNil(coordinator.errorMessage)
    }

    func testCanSignOutAgainAfterATimedOutSignOut() async {
        let steps = Steps()
        steps.holdDeviceStep = true
        let coordinator = makeCoordinator(steps, limit: .milliseconds(50))
        await coordinator.signOut()
        steps.releaseDeviceStep()

        steps.holdDeviceStep = false
        let ran = await coordinator.signOut()
        XCTAssertTrue(ran)

        XCTAssertEqual(steps.log, ["unregister", "signOut", "unregister", "signOut"])
        XCTAssertFalse(coordinator.isSigningOut)
    }
}
