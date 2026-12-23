import XCTest
@testable import awards_with_friends

final class InviteMessageTests: XCTestCase {
    func testNamesTheShowCodeAndDownloadLink() {
        XCTAssertEqual(
            InviteMessage.text(eventDisplayName: "Golden Globes", inviteCode: "ABC234"),
            "Join my Golden Globes competition!\n\nUse invite code: ABC234\n\nDownload Awards With Friends:\nhttps://apps.apple.com/app/id1638720136"
        )
    }

    func testLeavesOutAnUnknownShow() {
        for name in [nil, "", "  ", EventTypeCache.unknownDisplayName] {
            let text = InviteMessage.text(eventDisplayName: name, inviteCode: "ABC234")
            XCTAssertTrue(text.hasPrefix("Join my awards competition!"), text)
            XCTAssertFalse(text.contains("Oscar"), text)
        }
    }
}
