import XCTest
@testable import awards_with_friends

final class NomineePosterCellStateTests: XCTestCase {

    // MARK: - Helpers

    private func makeNominee(
        title: String = "Anora",
        subtitle: String? = nil,
        imageUrl: String = "https://image.tmdb.org/t/p/w200/abc.jpg",
        trailer: String? = nil
    ) -> Nominee {
        Nominee(id: "n1", title: title, subtitle: subtitle, imageUrl: imageUrl, tmdbId: nil, trailerYouTubeId: trailer)
    }

    private func makeState(
        _ nominee: Nominee,
        selected: Bool = false,
        winner: Bool = false,
        locked: Bool = false
    ) -> NomineePosterCellState {
        NomineePosterCellState(nominee: nominee, isSelected: selected, isWinner: winner, isLocked: locked)
    }

    // MARK: - Title

    func testTitleIsKeptAsGiven() {
        let state = makeState(makeNominee(title: "  Anora "))
        XCTAssertEqual(state.title, "  Anora ")
    }

    // MARK: - Subtitle

    func testSubtitleNilWhenMissing() {
        let state = makeState(makeNominee(subtitle: nil))
        XCTAssertNil(state.subtitle)
    }

    func testSubtitleNilWhenEmptyOrWhitespace() {
        XCTAssertNil(makeState(makeNominee(subtitle: "")).subtitle)
        XCTAssertNil(makeState(makeNominee(subtitle: "   \n")).subtitle)
    }

    func testSubtitleIsTrimmed() {
        let state = makeState(makeNominee(subtitle: "  Sean Baker  "))
        XCTAssertEqual(state.subtitle, "Sean Baker")
    }

    // MARK: - Image URL

    func testImageURLNilWhenEmptyOrWhitespace() {
        XCTAssertNil(makeState(makeNominee(imageUrl: "")).imageURL)
        XCTAssertNil(makeState(makeNominee(imageUrl: "   ")).imageURL)
    }

    func testImageURLNilWithoutHttpScheme() {
        XCTAssertNil(makeState(makeNominee(imageUrl: "not a url")).imageURL)
        XCTAssertNil(makeState(makeNominee(imageUrl: "ftp://example.com/a.jpg")).imageURL)
    }

    func testImageURLParsedAndTrimmed() {
        let state = makeState(makeNominee(imageUrl: "  https://example.com/posters/abc.jpg  "))
        XCTAssertEqual(state.imageURL, URL(string: "https://example.com/posters/abc.jpg")!)
    }

    func testImageURLUpgradesSmallTMDBSize() {
        let state = makeState(makeNominee(imageUrl: "https://image.tmdb.org/t/p/w200/abc.jpg"))
        XCTAssertEqual(state.imageURL, URL(string: "https://image.tmdb.org/t/p/w500/abc.jpg")!)
    }

    func testImageURLAcceptsUppercaseHttpScheme() {
        let state = makeState(makeNominee(imageUrl: "HTTP://example.com/a.jpg"))
        XCTAssertNotNil(state.imageURL)
    }

    // MARK: - Trailer

    func testHasTrailer() {
        XCTAssertFalse(makeState(makeNominee(trailer: nil)).hasTrailer)
        XCTAssertFalse(makeState(makeNominee(trailer: "")).hasTrailer)
        XCTAssertFalse(makeState(makeNominee(trailer: "  ")).hasTrailer)
        XCTAssertTrue(makeState(makeNominee(trailer: "dQw4w9WgXcQ")).hasTrailer)
    }

    func testPlayButtonShownWhenTrailerEvenIfLocked() {
        let withTrailer = makeState(makeNominee(trailer: "abc"), locked: true)
        XCTAssertTrue(withTrailer.showsPlayButton)

        let withoutTrailer = makeState(makeNominee(trailer: nil), locked: true)
        XCTAssertFalse(withoutTrailer.showsPlayButton)
    }

    // MARK: - Selection

    func testSelectionMatrix() {
        // (selected, locked) -> (showsSelection, isSelectable)

        let selectedOpen = makeState(makeNominee(), selected: true, locked: false)
        XCTAssertTrue(selectedOpen.showsSelection, "selected, not locked: showsSelection")
        XCTAssertTrue(selectedOpen.isSelectable, "selected, not locked: isSelectable")

        let selectedLocked = makeState(makeNominee(), selected: true, locked: true)
        XCTAssertFalse(selectedLocked.showsSelection, "selected, locked: showsSelection")
        XCTAssertFalse(selectedLocked.isSelectable, "selected, locked: isSelectable")

        let unselectedOpen = makeState(makeNominee(), selected: false, locked: false)
        XCTAssertFalse(unselectedOpen.showsSelection, "not selected, not locked: showsSelection")
        XCTAssertTrue(unselectedOpen.isSelectable, "not selected, not locked: isSelectable")

        let unselectedLocked = makeState(makeNominee(), selected: false, locked: true)
        XCTAssertFalse(unselectedLocked.showsSelection, "not selected, locked: showsSelection")
        XCTAssertFalse(unselectedLocked.isSelectable, "not selected, locked: isSelectable")
    }

    // MARK: - Winner

    func testWinnerShownEvenWhenLocked() {
        let state = makeState(makeNominee(), winner: true, locked: true)
        XCTAssertTrue(state.showsWinner)
    }

    // MARK: - Border

    func testBorderWinnerWinsOverSelected() {
        let state = makeState(makeNominee(), selected: true, winner: true, locked: false)
        XCTAssertEqual(state.border, NomineePosterBorder.winner)
    }

    func testBorderWinnerWhenLocked() {
        let state = makeState(makeNominee(), winner: true, locked: true)
        XCTAssertEqual(state.border, NomineePosterBorder.winner)
    }

    func testBorderSelected() {
        let state = makeState(makeNominee(), selected: true, winner: false, locked: false)
        XCTAssertEqual(state.border, NomineePosterBorder.selected)
    }

    func testBorderNoneWhenSelectedButLocked() {
        let state = makeState(makeNominee(), selected: true, winner: false, locked: true)
        XCTAssertEqual(state.border, NomineePosterBorder.none)
    }

    func testBorderNoneByDefault() {
        let state = makeState(makeNominee())
        XCTAssertEqual(state.border, NomineePosterBorder.none)
    }

    // MARK: - Accessibility label

    func testAccessibilityLabelTitleOnly() {
        let state = makeState(makeNominee(title: "Anora", subtitle: nil))
        XCTAssertEqual(state.accessibilityLabel, "Anora")
    }

    func testAccessibilityLabelWithSubtitle() {
        let state = makeState(makeNominee(title: "Mikey Madison", subtitle: "Anora"))
        XCTAssertEqual(state.accessibilityLabel, "Mikey Madison, Anora")
    }

    func testAccessibilityLabelWinner() {
        let withSubtitle = makeState(makeNominee(title: "Anora", subtitle: "Sean Baker"), winner: true)
        XCTAssertEqual(withSubtitle.accessibilityLabel, "Anora, Sean Baker, Winner")

        let withoutSubtitle = makeState(makeNominee(title: "Anora", subtitle: nil), winner: true)
        XCTAssertEqual(withoutSubtitle.accessibilityLabel, "Anora, Winner")
    }

    func testAccessibilityLabelIgnoresWhitespaceSubtitle() {
        let state = makeState(makeNominee(title: "Anora", subtitle: "   "))
        XCTAssertEqual(state.accessibilityLabel, "Anora")
    }

    // MARK: - Play button accessibility label

    func testPlayButtonAccessibilityLabel() {
        let plain = makeState(makeNominee(title: "Anora", trailer: "abc"))
        XCTAssertEqual(plain.playButtonAccessibilityLabel, "Play trailer for Anora")

        let quoted = makeState(makeNominee(title: "\"El Mal\"", trailer: "abc"))
        XCTAssertEqual(quoted.playButtonAccessibilityLabel, "Play trailer for \"El Mal\"")
    }
}
