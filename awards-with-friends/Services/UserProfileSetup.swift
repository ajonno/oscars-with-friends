import Foundation

/// What the app knows about the signed-in Firebase user when it sets up `users/{uid}`.
struct SignedInProfileSource: Equatable {
    /// Firebase Auth's display name. After an email sign-up it holds the name typed on the form.
    var authDisplayName: String?
    var email: String?
    /// Firebase Auth's photo URL, as a string.
    var photoURL: String?
}

/// Sets up the signed-in user's profile document, `users/{uid}`, after sign-up or sign-in, then
/// uploads this device's push token.
///
/// The backend can create `users/{uid}` at any moment after an account is made: the `onUserCreated`
/// Auth trigger does, and so does `updateFcmToken`, which the app calls about a second after every
/// sign-in. The app used to read the document and, if it was missing, replace it with a non-merge
/// write holding `fcmTokens: []`, so a token the server saved between that read and that write was
/// wiped, and the new user got no pushes until a later launch uploaded it again. Hence:
/// - The profile is merged and never contains `fcmTokens`, so it can't remove a token however the
///   document was created. Only the `updateFcmToken` and `removeFcmToken` callables write tokens, and
///   `onUserCreated` adds `fcmTokens: []` if the field is still missing.
/// - A new account's profile is written even when the document already exists. A document the
///   server created has a worse display name: neither the Auth trigger nor the ID token knows the
///   name typed at sign-up or Apple's full name, so the server falls back to the email prefix.
/// - A returning account's profile is written only when the document is missing, so a stored profile
///   is never replaced. If the document can't be read, nothing is written.
/// - Whenever the profile was written, or a write was tried, the push token is uploaded afterwards,
///   so the last write to the document is always one that adds the token.
///
/// The Firestore and token steps are injected, so the logic is tested without Firebase.
struct UserProfileSetup {
    /// Whether `users/{uid}` exists. Throws when it can't be read (offline, say).
    var profileExists: () async throws -> Bool
    /// Merges `fields` into `users/{uid}` (`setData(_:merge: true)` in the app).
    var mergeProfile: (_ fields: [String: Any]) async throws -> Void
    /// Uploads this device's FCM token to the signed-in account. Must not throw.
    var uploadPushToken: () async -> Void
    /// The value written to `createdAt` and `updatedAt` (`FieldValue.serverTimestamp()` in the app).
    var serverTimestamp: () -> Any
    /// Where a failed step is reported.
    var log: (String) -> Void = { print($0) }

    /// What `run` did with the profile.
    enum Outcome: Equatable {
        /// The profile was merged into the document.
        case wrote
        /// Returning account whose document exists: left alone.
        case alreadyExists
        /// Returning account whose document couldn't be read: left alone.
        case readFailed
        /// The merge was tried and threw.
        case writeFailed
    }

    /// Sets up the profile, then uploads the push token if a write was tried.
    ///
    /// - Parameters:
    ///   - source: The signed-in user's Auth details.
    ///   - appleFullName: The full name Apple hands over, only on the first Sign in with Apple.
    ///   - isNewAccount: True for an email sign-up, and when Firebase reports a new user for an Apple
    ///     or Google sign-in (`AuthDataResult.additionalUserInfo?.isNewUser`).
    @discardableResult
    func run(
        source: SignedInProfileSource,
        appleFullName: PersonNameComponents?,
        isNewAccount: Bool
    ) async -> Outcome {
        let outcome = await setUpProfile(source: source, appleFullName: appleFullName, isNewAccount: isNewAccount)
        switch outcome {
        case .wrote, .writeFailed:
            await uploadPushToken()
        case .alreadyExists, .readFailed:
            break
        }
        return outcome
    }

    private func setUpProfile(
        source: SignedInProfileSource,
        appleFullName: PersonNameComponents?,
        isNewAccount: Bool
    ) async -> Outcome {
        if !isNewAccount {
            do {
                if try await profileExists() {
                    return .alreadyExists
                }
            } catch {
                log("Error reading user document: \(error)")
                return .readFailed
            }
        }

        let fields = Self.profileFields(source: source, appleFullName: appleFullName, serverTimestamp: serverTimestamp())
        do {
            try await mergeProfile(fields)
            return .wrote
        } catch {
            log("Error writing user document: \(error)")
            return .writeFailed
        }
    }

    /// The name stored for a new profile: Auth's display name, else Apple's full name, else the part of
    /// the email before "@", else "User".
    static func displayName(
        authDisplayName: String?,
        appleFullName: PersonNameComponents?,
        email: String?
    ) -> String {
        var name = authDisplayName ?? ""
        if name.isEmpty, let appleFullName {
            name = [appleFullName.givenName, appleFullName.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
        }
        if name.isEmpty {
            name = email?.components(separatedBy: "@").first ?? "User"
        }
        return name
    }

    /// The fields merged into `users/{uid}`. Never includes `fcmTokens`.
    ///
    /// `createdAt` is included every time. It is only written for a new account or a missing document,
    /// and a document the server made for a new account is seconds old, so replacing its time moves it
    /// by those seconds at most.
    static func profileFields(
        source: SignedInProfileSource,
        appleFullName: PersonNameComponents?,
        serverTimestamp: Any
    ) -> [String: Any] {
        [
            "email": source.email ?? "",
            "displayName": displayName(
                authDisplayName: source.authDisplayName,
                appleFullName: appleFullName,
                email: source.email
            ),
            "photoUrl": source.photoURL ?? NSNull(),
            "createdAt": serverTimestamp,
            "updatedAt": serverTimestamp
        ]
    }
}
