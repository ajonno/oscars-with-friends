import Foundation
import AuthenticationServices
import GoogleSignIn

/// What the login and sign-up screens show for one sign-in or sign-up attempt (CODE_REVIEW M6).
///
/// Every attempt starts by clearing the shown message, so an error from an earlier attempt never
/// survives into a later one, and a user closing the Apple or Google sheet shows nothing.
enum AuthAttempt {
    /// Runs `body` as one attempt. Clears the message first, then shows this attempt's failure, if
    /// any. Returns true when `body` finished without throwing.
    @discardableResult
    static func run(
        setMessage: (String?) -> Void,
        _ body: () async throws -> Void
    ) async -> Bool {
        setMessage(nil)
        do {
            try await body()
            return true
        } catch {
            setMessage(message(for: error))
            return false
        }
    }

    /// The message to show for `error`, or nil when the user cancelled the Apple or Google sheet.
    static func message(for error: Error) -> String? {
        isUserCancel(error) ? nil : error.localizedDescription
    }

    /// True for `ASAuthorizationError.canceled` and `GIDSignInError.canceled`.
    static func isUserCancel(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == ASAuthorizationError.errorDomain,
           nsError.code == ASAuthorizationError.Code.canceled.rawValue {
            return true
        }
        if nsError.domain == kGIDSignInErrorDomain,
           nsError.code == GIDSignInError.Code.canceled.rawValue {
            return true
        }
        return false
    }
}

/// A sign-in step that failed before Firebase was reached, with the message to show.
struct AuthAttemptFailure: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}
