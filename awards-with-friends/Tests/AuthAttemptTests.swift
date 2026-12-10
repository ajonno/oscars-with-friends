import XCTest
import AuthenticationServices
import GoogleSignIn
@testable import awards_with_friends

/// CODE_REVIEW M6: the login and sign-up screens must only show the current attempt's error.
@MainActor
final class AuthAttemptTests: XCTestCase {

    private struct NetworkFailure: LocalizedError {
        var errorDescription: String? { "The network connection was lost." }
    }

    /// Stands in for `AuthService.errorMessage`, recording every write.
    private final class MessageBox {
        var message: String?
        var writes: [String?] = []

        init(_ message: String? = nil) {
            self.message = message
        }

        func set(_ newValue: String?) {
            message = newValue
            writes.append(newValue)
        }
    }

    private let appleCancel = NSError(
        domain: ASAuthorizationError.errorDomain,
        code: ASAuthorizationError.Code.canceled.rawValue
    )

    private let googleCancel = NSError(
        domain: kGIDSignInErrorDomain,
        code: GIDSignInError.Code.canceled.rawValue
    )

    // MARK: - Clearing

    func testEarlierErrorIsClearedBeforeTheAttemptRuns() async {
        let box = MessageBox("The identity provider configuration is not found.")
        var messageSeenByBody: String?? = .none

        await AuthAttempt.run(setMessage: box.set) {
            messageSeenByBody = .some(box.message)
        }

        XCTAssertEqual(messageSeenByBody, .some(nil))
    }

    func testSuccessfulAttemptLeavesNoMessageAndReturnsTrue() async {
        let box = MessageBox("The supplied auth credential is malformed or has expired.")

        let succeeded = await AuthAttempt.run(setMessage: box.set) {}

        XCTAssertTrue(succeeded)
        XCTAssertNil(box.message)
        XCTAssertEqual(box.writes, [nil])
    }

    // MARK: - Failures

    func testFailureShowsThisAttemptsErrorAndReturnsFalse() async {
        let box = MessageBox("An older error")

        let succeeded = await AuthAttempt.run(setMessage: box.set) {
            throw NetworkFailure()
        }

        XCTAssertFalse(succeeded)
        XCTAssertEqual(box.message, "The network connection was lost.")
        XCTAssertEqual(box.writes, [nil, "The network connection was lost."])
    }

    func testAuthAttemptFailureShowsItsMessage() async {
        let box = MessageBox()

        await AuthAttempt.run(setMessage: box.set) {
            throw AuthAttemptFailure("Unable to fetch identity token")
        }

        XCTAssertEqual(box.message, "Unable to fetch identity token")
    }

    func testFailedAttemptThenSuccessfulAttemptEndsClean() async {
        let box = MessageBox()

        await AuthAttempt.run(setMessage: box.set) { throw NetworkFailure() }
        XCTAssertNotNil(box.message)

        await AuthAttempt.run(setMessage: box.set) {}
        XCTAssertNil(box.message)
    }

    // MARK: - User cancels

    func testClosingTheAppleSheetShowsNothing() async {
        let box = MessageBox("An older error")

        let succeeded = await AuthAttempt.run(setMessage: box.set) { throw self.appleCancel }

        XCTAssertFalse(succeeded)
        XCTAssertNil(box.message)
        XCTAssertEqual(box.writes, [nil, nil])
    }

    func testClosingTheGoogleSheetShowsNothing() async {
        let box = MessageBox()

        await AuthAttempt.run(setMessage: box.set) { throw self.googleCancel }

        XCTAssertNil(box.message)
    }

    func testAppleCancelArrivingAsTheSwiftErrorTypeIsACancel() {
        XCTAssertTrue(AuthAttempt.isUserCancel(ASAuthorizationError(.canceled)))
        XCTAssertNil(AuthAttempt.message(for: ASAuthorizationError(.canceled)))
    }

    func testOtherAppleErrorsAreShown() {
        let failed = NSError(
            domain: ASAuthorizationError.errorDomain,
            code: ASAuthorizationError.Code.failed.rawValue
        )
        XCTAssertFalse(AuthAttempt.isUserCancel(failed))
        XCTAssertNotNil(AuthAttempt.message(for: failed))
    }

    func testOtherGoogleErrorsAreShown() {
        let keychain = NSError(
            domain: kGIDSignInErrorDomain,
            code: GIDSignInError.Code.keychain.rawValue
        )
        XCTAssertFalse(AuthAttempt.isUserCancel(keychain))
        XCTAssertNotNil(AuthAttempt.message(for: keychain))
    }

    func testCancelCodeFromAnotherDomainIsNotACancel() {
        let other = NSError(domain: "FIRAuthErrorDomain", code: ASAuthorizationError.Code.canceled.rawValue)
        XCTAssertFalse(AuthAttempt.isUserCancel(other))
        XCTAssertEqual(AuthAttempt.message(for: other), other.localizedDescription)
    }
}
