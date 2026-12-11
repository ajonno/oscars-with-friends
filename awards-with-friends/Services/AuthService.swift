import Foundation
import FirebaseAuth
import FirebaseFirestore
import AuthenticationServices
import GoogleSignIn
import CryptoKit

@Observable
final class AuthService {
    var user: FirebaseAuth.User?
    var isLoading = true
    var errorMessage: String?

    /// Progress and errors of the current sign-out. Views read `isSigningOut` to show progress and block
    /// the signed-in screens while it runs.
    let signOutCoordinator = SignOutCoordinator(
        unregisterDevice: {
            // Detach this device's push token while still signed in. Never throws; times out after 5 s.
            await NotificationService.shared.unregisterDeviceBeforeSignOut()
        },
        signOutLocally: {
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
        }
    )

    var isSigningOut: Bool { signOutCoordinator.isSigningOut }

    private var authStateHandler: AuthStateDidChangeListenerHandle?
    private var currentNonce: String?

    init() {
        authStateHandler = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            self?.user = user
            self?.isLoading = false
        }
    }

    deinit {
        if let handler = authStateHandler {
            Auth.auth().removeStateDidChangeListener(handler)
        }
    }

    // MARK: - Sign in with Apple

    func handleSignInWithAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        // A new attempt starts here, when the user taps the button: drop any earlier error.
        errorMessage = nil
        let nonce = randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
    }

    func handleSignInWithAppleCompletion(_ result: Result<ASAuthorization, Error>) async {
        // Closing the Apple sheet arrives here as `ASAuthorizationError.canceled` and shows nothing.
        await AuthAttempt.run(setMessage: { self.errorMessage = $0 }) {
            let authorization = try result.get()
            guard let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                return
            }
            guard let nonce = currentNonce,
                  let appleIDToken = appleIDCredential.identityToken,
                  let idTokenString = String(data: appleIDToken, encoding: .utf8) else {
                throw AuthAttemptFailure("Unable to fetch identity token")
            }

            let credential = OAuthProvider.appleCredential(
                withIDToken: idTokenString,
                rawNonce: nonce,
                fullName: appleIDCredential.fullName
            )

            let authResult = try await Auth.auth().signIn(with: credential)
            await setUpProfile(
                for: authResult.user,
                appleFullName: appleIDCredential.fullName,
                isNewAccount: authResult.additionalUserInfo?.isNewUser ?? false
            )
        }
    }

    // MARK: - Google Sign In

    func signInWithGoogle() async {
        // Closing the Google sheet throws `GIDSignInError.canceled` and shows nothing.
        await AuthAttempt.run(setMessage: { self.errorMessage = $0 }) {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let rootViewController = windowScene.windows.first?.rootViewController else {
                throw AuthAttemptFailure("Unable to get root view controller")
            }

            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            guard let idToken = result.user.idToken?.tokenString else {
                throw AuthAttemptFailure("Unable to get ID token")
            }

            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )

            let authResult = try await Auth.auth().signIn(with: credential)
            await setUpProfile(
                for: authResult.user,
                appleFullName: nil,
                isNewAccount: authResult.additionalUserInfo?.isNewUser ?? false
            )
        }
    }

    // MARK: - Email/Password

    func signIn(email: String, password: String) async {
        await AuthAttempt.run(setMessage: { self.errorMessage = $0 }) {
            _ = try await Auth.auth().signIn(withEmail: email, password: password)
        }
    }

    /// Returns true when the account was created. `SignUpView` dismisses on this attempt's result
    /// only, never on whether an older error happens to be set.
    @discardableResult
    func signUp(email: String, password: String, displayName: String) async -> Bool {
        await AuthAttempt.run(setMessage: { self.errorMessage = $0 }) {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)

            // Update display name
            let changeRequest = result.user.createProfileChangeRequest()
            changeRequest.displayName = displayName
            try await changeRequest.commitChanges()

            await setUpProfile(for: result.user, appleFullName: nil, isNewAccount: true)
        }
    }

    // MARK: - Sign Out

    /// Detaches the push token, then signs out. A second call while one is running does nothing.
    /// Failures land in `signOutCoordinator.errorMessage`.
    func signOut() async {
        // The login screen should open clean, without an error from before this session.
        errorMessage = nil
        await signOutCoordinator.signOut()
    }

    // MARK: - Delete Account

    func deleteAccount() async throws {
        guard Auth.auth().currentUser != nil else {
            throw NSError(domain: "AuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No user signed in"])
        }

        // Delete all user data and Firebase Auth account via cloud function
        // The cloud function uses Admin SDK to delete the auth account,
        // which avoids the "requires recent authentication" issue
        try await CloudFunctionsService.shared.deleteAccount()

        // Sign out locally (the server-side account is already deleted)
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        errorMessage = nil
    }

    // MARK: - Private Helpers

    /// Writes the profile to `users/{uid}` (merged, never touching `fcmTokens`), then uploads this
    /// device's push token. See `UserProfileSetup` for why. Failures are logged, not shown: the
    /// backend's `onUserCreated` still creates the document.
    private func setUpProfile(
        for user: FirebaseAuth.User,
        appleFullName: PersonNameComponents?,
        isNewAccount: Bool
    ) async {
        let userRef = Firestore.firestore().collection("users").document(user.uid)
        let setup = UserProfileSetup(
            profileExists: { try await userRef.getDocument().exists },
            mergeProfile: { fields in try await userRef.setData(fields, merge: true) },
            uploadPushToken: { await NotificationService.shared.syncTokenWithServer() },
            serverTimestamp: { FieldValue.serverTimestamp() }
        )
        await setup.run(
            source: SignedInProfileSource(
                authDisplayName: user.displayName,
                email: user.email,
                photoURL: user.photoURL?.absoluteString
            ),
            appleFullName: appleFullName,
            isNewAccount: isNewAccount
        )
    }

    private func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var randomBytes = [UInt8](repeating: 0, count: length)
        let errorCode = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        if errorCode != errSecSuccess {
            fatalError("Unable to generate nonce. SecRandomCopyBytes failed with OSStatus \(errorCode)")
        }

        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        let nonce = randomBytes.map { byte in
            charset[Int(byte) % charset.count]
        }
        return String(nonce)
    }

    private func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.compactMap { String(format: "%02x", $0) }.joined()
    }
}
