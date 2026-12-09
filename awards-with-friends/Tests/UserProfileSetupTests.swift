import XCTest
@testable import awards_with_friends

@MainActor
final class UserProfileSetupTests: XCTestCase {

    private struct ReadFailure: Error {}
    private struct WriteFailure: Error {}

    /// Records every injected step, in order, and lets a test choose what each step does.
    private final class Steps {
        var log: [String] = []
        var documentExists = false
        var readError: Error?
        var writeError: Error?
        var mergedFields: [[String: Any]] = []
        var logged: [String] = []
    }

    private func makeSetup(_ steps: Steps) -> UserProfileSetup {
        UserProfileSetup(
            profileExists: {
                steps.log.append("read")
                if let error = steps.readError { throw error }
                return steps.documentExists
            },
            mergeProfile: { fields in
                steps.log.append("merge")
                steps.mergedFields.append(fields)
                if let error = steps.writeError { throw error }
            },
            uploadPushToken: {
                steps.log.append("upload")
            },
            serverTimestamp: { "SERVER_TIME" },
            log: { steps.logged.append($0) }
        )
    }

    private let typedName = SignedInProfileSource(authDisplayName: "Jo Bloggs", email: "jo@example.com", photoURL: nil)

    private func appleName(given: String?, family: String?) -> PersonNameComponents {
        var name = PersonNameComponents()
        name.givenName = given
        name.familyName = family
        return name
    }

    // MARK: - Flow

    /// A new account is merged without reading the document, then the push token is uploaded.
    func testNewAccountMergesWithoutReadingThenUploadsToken() async {
        let steps = Steps()
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: true)

        XCTAssertEqual(outcome, .wrote)
        XCTAssertEqual(steps.log, ["merge", "upload"])
        XCTAssertEqual(steps.mergedFields.count, 1)
        XCTAssertTrue(steps.logged.isEmpty)
    }

    /// A new account is written even when the server already created the document, keeping the typed name.
    func testNewAccountWritesEvenWhenServerAlreadyCreatedDocument() async {
        let steps = Steps()
        steps.documentExists = true
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: true)

        XCTAssertEqual(outcome, .wrote)
        XCTAssertEqual(steps.log, ["merge", "upload"])
        XCTAssertEqual(steps.mergedFields.first?["displayName"] as? String, "Jo Bloggs")
    }

    /// A returning account whose document exists is left alone: no write and no token upload.
    func testReturningAccountWithExistingDocumentIsLeftAlone() async {
        let steps = Steps()
        steps.documentExists = true
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: false)

        XCTAssertEqual(outcome, .alreadyExists)
        XCTAssertEqual(steps.log, ["read"])
        XCTAssertTrue(steps.mergedFields.isEmpty)
        XCTAssertTrue(steps.logged.isEmpty)
    }

    /// A returning account whose document is missing gets a profile, then the token is uploaded.
    func testReturningAccountWithMissingDocumentGetsProfile() async {
        let steps = Steps()
        steps.documentExists = false
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: false)

        XCTAssertEqual(outcome, .wrote)
        XCTAssertEqual(steps.log, ["read", "merge", "upload"])
    }

    /// A returning account whose document can't be read writes nothing, skips the upload, and logs the error.
    func testReturningAccountReadFailureWritesNothingAndSkipsUpload() async {
        let steps = Steps()
        steps.readError = ReadFailure()
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: false)

        XCTAssertEqual(outcome, .readFailed)
        XCTAssertEqual(steps.log, ["read"])
        XCTAssertTrue(steps.mergedFields.isEmpty)
        XCTAssertEqual(steps.logged.count, 1)
        XCTAssertTrue(steps.logged.first?.hasPrefix("Error reading user document") == true)
    }

    /// A failed write for a new account is logged, and the push token is still uploaded.
    func testNewAccountWriteFailureStillUploadsToken() async {
        let steps = Steps()
        steps.writeError = WriteFailure()
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: true)

        XCTAssertEqual(outcome, .writeFailed)
        XCTAssertEqual(steps.log, ["merge", "upload"])
        XCTAssertEqual(steps.logged.count, 1)
        XCTAssertTrue(steps.logged.first?.hasPrefix("Error writing user document") == true)
    }

    /// A failed write for a returning account with no document is logged, and the push token is still uploaded.
    func testReturningAccountWriteFailureStillUploadsToken() async {
        let steps = Steps()
        steps.documentExists = false
        steps.writeError = WriteFailure()
        let setup = makeSetup(steps)

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: false)

        XCTAssertEqual(outcome, .writeFailed)
        XCTAssertEqual(steps.log, ["read", "merge", "upload"])
    }

    /// The push token is uploaded only after a slow merge has finished.
    func testUploadWaitsForSlowMerge() async {
        let steps = Steps()
        let setup = UserProfileSetup(
            profileExists: {
                steps.log.append("read")
                return false
            },
            mergeProfile: { _ in
                steps.log.append("merge-start")
                try await Task.sleep(for: .milliseconds(50))
                steps.log.append("merge-end")
            },
            uploadPushToken: {
                steps.log.append("upload")
            },
            serverTimestamp: { "SERVER_TIME" },
            log: { steps.logged.append($0) }
        )

        let outcome = await setup.run(source: typedName, appleFullName: nil, isNewAccount: true)

        XCTAssertEqual(outcome, .wrote)
        XCTAssertEqual(steps.log, ["merge-start", "merge-end", "upload"])
    }

    /// A new Sign in with Apple account gets Apple's full name as its stored display name.
    func testAppleFullNameIsStoredForNewAppleAccount() async {
        let steps = Steps()
        let setup = makeSetup(steps)
        let source = SignedInProfileSource(
            authDisplayName: nil,
            email: "abc123@privaterelay.appleid.com",
            photoURL: nil
        )

        await setup.run(source: source, appleFullName: appleName(given: "Jo", family: "Bloggs"), isNewAccount: true)

        XCTAssertEqual(steps.mergedFields.first?["displayName"] as? String, "Jo Bloggs")
    }

    // MARK: - Profile fields

    /// The merged fields never include fcmTokens, so a profile write can't remove a stored token.
    func testFieldsNeverContainFcmTokens() async {
        let fields = UserProfileSetup.profileFields(
            source: typedName,
            appleFullName: nil,
            serverTimestamp: "SERVER_TIME"
        )

        XCTAssertNil(fields["fcmTokens"])
        XCTAssertEqual(Set(fields.keys), ["email", "displayName", "photoUrl", "createdAt", "updatedAt"])
    }

    /// The profile fields carry the email, display name, a null photo URL, and the server timestamp.
    func testFieldValues() async {
        let fields = UserProfileSetup.profileFields(
            source: typedName,
            appleFullName: nil,
            serverTimestamp: "SERVER_TIME"
        )

        XCTAssertEqual(fields["email"] as? String, "jo@example.com")
        XCTAssertEqual(fields["displayName"] as? String, "Jo Bloggs")
        XCTAssertTrue(fields["photoUrl"] is NSNull)
        XCTAssertEqual(fields["createdAt"] as? String, "SERVER_TIME")
        XCTAssertEqual(fields["updatedAt"] as? String, "SERVER_TIME")
    }

    /// A photo URL from Auth is written as a string.
    func testPhotoUrlIsWrittenWhenPresent() async {
        let source = SignedInProfileSource(
            authDisplayName: "A",
            email: "a@b.com",
            photoURL: "https://example.com/p.jpg"
        )

        let fields = UserProfileSetup.profileFields(
            source: source,
            appleFullName: nil,
            serverTimestamp: "SERVER_TIME"
        )

        XCTAssertEqual(fields["photoUrl"] as? String, "https://example.com/p.jpg")
    }

    /// A missing email is written as an empty string rather than omitted.
    func testMissingEmailIsWrittenAsEmptyString() async {
        let source = SignedInProfileSource(authDisplayName: "A", email: nil, photoURL: nil)

        let fields = UserProfileSetup.profileFields(
            source: source,
            appleFullName: nil,
            serverTimestamp: "SERVER_TIME"
        )

        XCTAssertEqual(fields["email"] as? String, "")
    }

    // MARK: - Display name

    /// The Auth display name takes priority over Apple's full name.
    func testAuthNameWinsOverAppleName() {
        let name = UserProfileSetup.displayName(
            authDisplayName: "Auth Name",
            appleFullName: appleName(given: "Given", family: "Family"),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "Auth Name")
    }

    /// Apple's given and family names are joined when the Auth display name is missing.
    func testAppleNameUsedWhenAuthNameMissing() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: appleName(given: "Given", family: "Family"),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "Given Family")
    }

    /// Apple's full name is used when the Auth display name is an empty string.
    func testAppleNameUsedWhenAuthNameEmpty() {
        let name = UserProfileSetup.displayName(
            authDisplayName: "",
            appleFullName: appleName(given: "Given", family: "Family"),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "Given Family")
    }

    /// A given name alone is used as the display name.
    func testAppleGivenNameOnly() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: appleName(given: "Given", family: nil),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "Given")
    }

    /// A family name alone is used as the display name.
    func testAppleFamilyNameOnly() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: appleName(given: nil, family: "Family"),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "Family")
    }

    /// An Apple name with no parts falls back to the email prefix.
    func testEmptyAppleNameFallsBackToEmailPrefix() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: appleName(given: nil, family: nil),
            email: "x@y.com"
        )

        XCTAssertEqual(name, "x")
    }

    /// With no Auth or Apple name, the display name is the part of the email before "@".
    func testEmailPrefixWhenNoNames() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: nil,
            email: "jo.bloggs@example.com"
        )

        XCTAssertEqual(name, "jo.bloggs")
    }

    /// With no name and no email, the display name is "User".
    func testUserWhenNoNameOrEmail() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: nil,
            email: nil
        )

        XCTAssertEqual(name, "User")
    }

    /// An email with no "@" is used whole as the display name.
    func testEmailWithoutAtSignIsUsedWhole() {
        let name = UserProfileSetup.displayName(
            authDisplayName: nil,
            appleFullName: nil,
            email: "noatsign"
        )

        XCTAssertEqual(name, "noatsign")
    }
}
