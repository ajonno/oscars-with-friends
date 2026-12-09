import XCTest
import UserNotifications
@testable import awards_with_friends

final class NotificationRowStateTests: XCTestCase {

    // MARK: - Status mapping

    func testNotDeterminedMapsToNotAsked() {
        XCTAssertEqual(NotificationRowState(status: .notDetermined), .notAsked)
    }

    func testDeniedMapsToOff() {
        XCTAssertEqual(NotificationRowState(status: .denied), .off)
    }

    func testGrantedStatusesMapToOn() {
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            XCTAssertEqual(
                NotificationRowState(status: status),
                .on,
                "status \(status.rawValue)"
            )
        }
    }

    func testUnknownStatusMapsToOff() {
        guard let status = UNAuthorizationStatus(rawValue: 99) else { return }
        XCTAssertEqual(NotificationRowState(status: status), .off)
    }

    // MARK: - Presentation

    func testNotAskedPresentation() {
        let state = NotificationRowState.notAsked
        XCTAssertEqual(state.title, "Turn on notifications")
        XCTAssertNil(state.value)
        XCTAssertNil(state.hint)
        XCTAssertEqual(state.action, .requestPermission)
    }

    func testOffPresentation() {
        let state = NotificationRowState.off
        XCTAssertEqual(state.title, "Notifications")
        XCTAssertEqual(state.value, "Off")
        XCTAssertEqual(state.hint, "Turned off in Settings. Tap to change.")
        XCTAssertEqual(state.action, .openSettings)
    }

    func testOnPresentation() {
        let state = NotificationRowState.on
        XCTAssertEqual(state.title, "Notifications")
        XCTAssertEqual(state.value, "On")
        XCTAssertNil(state.hint)
        XCTAssertEqual(state.action, .openSettings)
    }

    // MARK: - Action

    func testOnlyNotAskedRequestsPermission() {
        for state in [NotificationRowState.notAsked, .off, .on] {
            XCTAssertEqual(
                state.action == .requestPermission,
                state == .notAsked,
                "state \(state)"
            )
        }
    }
}
