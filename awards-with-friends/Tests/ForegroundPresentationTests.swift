import XCTest
import UserNotifications
@testable import awards_with_friends

@MainActor
final class ForegroundPresentationTests: XCTestCase {

    func testForegroundPushIsShownAsBannerAndKeptInNotificationCenter() {
        let options = AppDelegate.foregroundPresentationOptions

        XCTAssertTrue(options.contains(.banner), "a push that arrives while the app is open shows a banner")
        XCTAssertTrue(options.contains(.list), "and stays in Notification Center in case the banner is missed")
        XCTAssertTrue(options.contains(.sound))
        XCTAssertTrue(options.contains(.badge))
    }

    func testForegroundOptionsAreExactlyBannerListSoundBadge() {
        XCTAssertEqual(AppDelegate.foregroundPresentationOptions, [.banner, .list, .sound, .badge])
    }
}
