import XCTest
import UserNotifications
@testable import awards_with_friends

final class NotificationPromptPolicyTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    // MARK: - Constants

    func testConstants() {
        XCTAssertEqual(NotificationPromptPolicy.snoozeInterval, 7 * day)
        XCTAssertEqual(NotificationPromptPolicy.maxDismissals, 3)
    }

    // MARK: - Eligible users

    func testNotDeterminedNeverDismissedShows() {
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: nil, dismissCount: 0, now: now)
        )
    }

    // MARK: - Already granted

    func testGrantedStatusesNeverShow() {
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            XCTAssertFalse(
                NotificationPromptPolicy.shouldShow(status: status, lastDismissedAt: nil, dismissCount: 0, now: now)
            )
        }
    }

    // MARK: - Denied

    func testDeniedNeverShows() {
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .denied, lastDismissedAt: nil, dismissCount: 0, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .denied, lastDismissedAt: now - 30 * day, dismissCount: 1, now: now)
        )
    }

    // MARK: - Snooze window

    func testWithinSnoozeDoesNotShow() {
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 1, dismissCount: 1, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - (7 * day - 1), dismissCount: 1, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 3 * day, dismissCount: 1, now: now)
        )
    }

    func testExactlySevenDaysShows() {
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 7 * day, dismissCount: 1, now: now)
        )
    }

    func testAfterSnoozeShows() {
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 8 * day, dismissCount: 1, now: now)
        )
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 8 * day, dismissCount: 2, now: now)
        )
    }

    // MARK: - Max dismissals

    func testMaxDismissalsNeverShowsAgain() {
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: nil, dismissCount: 3, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now - 365 * day, dismissCount: 3, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: nil, dismissCount: 4, now: now)
        )
    }

    // MARK: - Bad data

    func testNegativeCountTreatedAsZero() {
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: nil, dismissCount: -1, now: now)
        )
    }

    func testFutureDismissalDateCountsAsExpired() {
        XCTAssertTrue(
            NotificationPromptPolicy.shouldShow(status: .notDetermined, lastDismissedAt: now + 2 * day, dismissCount: 1, now: now)
        )
    }

    // MARK: - Ordering

    func testOrderingStatusBeatsEverything() {
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .authorized, lastDismissedAt: nil, dismissCount: 0, now: now)
        )
        XCTAssertFalse(
            NotificationPromptPolicy.shouldShow(status: .denied, lastDismissedAt: now - 8 * day, dismissCount: 0, now: now)
        )
    }
}

final class NotificationPromptStoreTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: NotificationPromptStore!

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    override func setUp() {
        super.setUp()
        suiteName = "NotificationPromptStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        store = NotificationPromptStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        suiteName = nil
        defaults = nil
        store = nil
        super.tearDown()
    }

    // MARK: - Fresh state

    func testFreshStoreHasNoDismissals() {
        XCTAssertNil(store.lastDismissedAt)
        XCTAssertEqual(store.dismissCount, 0)
        XCTAssertTrue(store.shouldShow(status: .notDetermined, now: now))
    }

    // MARK: - Recording

    func testRecordDismissalStoresDateAndCount() {
        store.recordDismissal(at: now)

        XCTAssertEqual(store.lastDismissedAt?.timeIntervalSince1970 ?? 0, now.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(store.dismissCount, 1)
        XCTAssertEqual(
            defaults.double(forKey: NotificationPromptStore.lastDismissedAtKey),
            now.timeIntervalSince1970,
            accuracy: 0.001
        )
        XCTAssertEqual(defaults.integer(forKey: NotificationPromptStore.dismissCountKey), 1)
    }

    // MARK: - Snooze with stored values

    func testSnoozeAfterRecording() {
        store.recordDismissal(at: now)

        XCTAssertFalse(store.shouldShow(status: .notDetermined, now: now + day))
        XCTAssertTrue(store.shouldShow(status: .notDetermined, now: now + 7 * day))
    }

    func testThreeDismissalsStopsPrompt() {
        store.recordDismissal(at: now)
        store.recordDismissal(at: now + 8 * day)
        store.recordDismissal(at: now + 16 * day)

        XCTAssertEqual(store.dismissCount, 3)
        XCTAssertFalse(store.shouldShow(status: .notDetermined, now: now + 100 * day))
    }

    // MARK: - Stored value sanitising

    func testStoredZeroOrNegativeDateMeansNeverDismissed() {
        defaults.set(0.0, forKey: NotificationPromptStore.lastDismissedAtKey)
        XCTAssertNil(store.lastDismissedAt)

        defaults.set(-5.0, forKey: NotificationPromptStore.lastDismissedAtKey)
        XCTAssertNil(store.lastDismissedAt)
    }

    func testNegativeStoredCountIsClamped() {
        defaults.set(-2, forKey: NotificationPromptStore.dismissCountKey)
        XCTAssertEqual(store.dismissCount, 0)

        store.recordDismissal(at: now)
        XCTAssertEqual(store.dismissCount, 1)
    }

    // MARK: - Reset

    func testResetClearsEverything() {
        store.recordDismissal(at: now)
        store.reset()

        XCTAssertNil(store.lastDismissedAt)
        XCTAssertEqual(store.dismissCount, 0)
        XCTAssertNil(defaults.object(forKey: NotificationPromptStore.lastDismissedAtKey))
        XCTAssertNil(defaults.object(forKey: NotificationPromptStore.dismissCountKey))
    }

    // MARK: - Status

    func testStoreRespectsStatus() {
        XCTAssertFalse(store.shouldShow(status: .denied, now: now))
        XCTAssertFalse(store.shouldShow(status: .authorized, now: now))
    }

    // MARK: - Keys

    func testKeysAreStable() {
        // These keys double as launch arguments for testing, so they must not change silently.
        XCTAssertEqual(NotificationPromptStore.lastDismissedAtKey, "notificationPrompt.lastDismissedAt")
        XCTAssertEqual(NotificationPromptStore.dismissCountKey, "notificationPrompt.dismissCount")
    }
}
