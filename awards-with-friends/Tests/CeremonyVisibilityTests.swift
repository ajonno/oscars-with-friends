import XCTest
@testable import awards_with_friends

// MARK: - Test helpers

private struct Item {
    let id: String
    let event: String
    let hidden: Bool?
    let status: CeremonyStatus
}

private func item(_ id: String, event: String = "Oscars", hidden: Bool? = false, status: CeremonyStatus = .upcoming) -> Item {
    Item(id: id, event: event, hidden: hidden, status: status)
}

private func offered(_ items: [Item]) -> [String] {
    CeremonyVisibility.offered(
        items,
        isHidden: { CeremonyVisibility.isHidden($0.hidden) },
        isCompleted: { CeremonyVisibility.isCompleted($0.status) }
    ).map(\.id)
}

private func eventNames(_ items: [Item]) -> [String] {
    CeremonyVisibility.eventNames(
        items,
        isHidden: { CeremonyVisibility.isHidden($0.hidden) },
        eventName: { $0.event }
    )
}

final class CeremonyVisibilityTests: XCTestCase {

    private let oscars27 = item("oscars-27")
    private let globes27Live = item("globes-27", event: "Golden Globes", status: .live)
    private let oscars26Completed = item("oscars-26", status: .completed)
    private let bafta26Complete = item("bafta-26", event: "BAFTA", status: .complete)
    private let codexHidden = item("codex-26", event: "Codex", hidden: true)
    private let oldHiddenCompleted = item("old-hidden", hidden: true, status: .completed)

    // MARK: - isHidden

    func testHiddenTrueIsHidden() {
        XCTAssertTrue(CeremonyVisibility.isHidden(true))
    }

    func testHiddenFalseIsVisible() {
        XCTAssertFalse(CeremonyVisibility.isHidden(false))
    }

    func testMissingHiddenFlagIsVisible() {
        XCTAssertFalse(CeremonyVisibility.isHidden(nil))
    }

    // MARK: - isCompleted

    func testBothCompletedSpellingsAreCompleted() {
        XCTAssertTrue(CeremonyVisibility.isCompleted(.complete))
        XCTAssertTrue(CeremonyVisibility.isCompleted(.completed))
    }

    func testUpcomingAndLiveAreNotCompleted() {
        XCTAssertFalse(CeremonyVisibility.isCompleted(.upcoming))
        XCTAssertFalse(CeremonyVisibility.isCompleted(.live))
    }

    // MARK: - visible

    func testVisibleDropsHiddenAndKeepsOrder() {
        let missingFlag = item("no-flag", hidden: nil)
        let visible = CeremonyVisibility.visible([codexHidden, oscars27, missingFlag, oscars26Completed]) {
            CeremonyVisibility.isHidden($0.hidden)
        }
        XCTAssertEqual(visible.map(\.id), ["oscars-27", "no-flag", "oscars-26"])
    }

    // MARK: - offered

    func testHiddenUpcomingCeremonyIsNotOffered() {
        XCTAssertEqual(offered([codexHidden, oscars27]), ["oscars-27"])
    }

    func testCompletedCeremoniesAreNotOfferedInEitherSpelling() {
        XCTAssertEqual(offered([oscars26Completed, bafta26Complete, oscars27]), ["oscars-27"])
    }

    func testHiddenAndCompletedCeremonyIsNotOffered() {
        XCTAssertEqual(offered([oldHiddenCompleted]), [])
    }

    func testMissingHiddenFlagIsOffered() {
        XCTAssertEqual(offered([item("no-flag", hidden: nil)]), ["no-flag"])
    }

    func testUpcomingAndLiveVisibleCeremoniesAreOfferedInTheGivenOrder() {
        let all = [globes27Live, codexHidden, oscars26Completed, oscars27, bafta26Complete]
        XCTAssertEqual(offered(all), ["globes-27", "oscars-27"])
    }

    func testEmptyListOffersNothing() {
        XCTAssertEqual(offered([]), [])
    }

    // MARK: - selection

    func testNoCurrentSelectionPicksTheFirstOffered() {
        XCTAssertEqual(CeremonyVisibility.selection(current: nil, offered: ["globes-27", "oscars-27"]), "globes-27")
    }

    func testCurrentSelectionIsKeptWhileStillOffered() {
        XCTAssertEqual(CeremonyVisibility.selection(current: "oscars-27", offered: ["globes-27", "oscars-27"]), "oscars-27")
    }

    func testCurrentSelectionNoLongerOfferedFallsBackToTheFirstOffered() {
        XCTAssertEqual(CeremonyVisibility.selection(current: "codex-26", offered: ["globes-27", "oscars-27"]), "globes-27")
    }

    func testNothingOfferedSelectsNothing() {
        XCTAssertNil(CeremonyVisibility.selection(current: nil, offered: []))
        XCTAssertNil(CeremonyVisibility.selection(current: "oscars-27", offered: []))
    }

    /// The bug: Create listed every ceremony and preselected the first, hidden or completed.
    func testHiddenOrCompletedCeremonyListedFirstIsNeverTheDefault() {
        let ids = offered([codexHidden, oscars26Completed, oscars27])
        XCTAssertEqual(CeremonyVisibility.selection(current: nil, offered: ids), "oscars-27")
    }

    // MARK: - eventNames

    func testEventWithOnlyHiddenCeremoniesGetsNoPill() {
        XCTAssertEqual(eventNames([codexHidden, oscars27, globes27Live]), ["Golden Globes", "Oscars"])
    }

    func testEventWithAVisibleCeremonyKeepsItsPillWhenAnotherIsHidden() {
        let oscarsHidden = item("oscars-hidden", hidden: true)
        XCTAssertEqual(eventNames([oscarsHidden, oscars27]), ["Oscars"])
    }

    func testCompletedCeremoniesStillGiveTheirEventAPill() {
        XCTAssertEqual(eventNames([bafta26Complete]), ["BAFTA"])
    }

    func testEventNamesAreDistinctAndSorted() {
        let all = [oscars27, globes27Live, oscars26Completed, bafta26Complete]
        XCTAssertEqual(eventNames(all), ["BAFTA", "Golden Globes", "Oscars"])
    }

    func testOnlyHiddenCeremoniesGiveNoPills() {
        XCTAssertEqual(eventNames([codexHidden, oldHiddenCompleted]), [])
    }
}
