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
        locked: Bool = false,
        savedPick: Bool = false
    ) -> NomineePosterCellState {
        NomineePosterCellState(nominee: nominee, isSelected: selected, isWinner: winner, isLocked: locked, isSavedPick: savedPick)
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
        XCTAssertTrue(selectedLocked.showsSelection, "selected, locked: showsSelection")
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

    func testBorderSelectedWhenLocked() {
        // While locked the sheet passes only the submitted pick, and it keeps its border.
        let state = makeState(makeNominee(), selected: true, winner: false, locked: true)
        XCTAssertEqual(state.border, NomineePosterBorder.selected)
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

    // MARK: - Card tap action

    func testCardTapSelectsWhenUnlocked() {
        let withTrailer = makeState(makeNominee(trailer: "abc"))
        XCTAssertEqual(withTrailer.cardTapAction, .select)

        let withoutTrailer = makeState(makeNominee(trailer: nil))
        XCTAssertEqual(withoutTrailer.cardTapAction, .select)
    }

    func testCardTapPlaysTrailerWhenLockedWithTrailer() {
        let state = makeState(makeNominee(trailer: "abc"), locked: true)
        XCTAssertEqual(state.cardTapAction, .playTrailer)
    }

    func testCardTapDoesNothingWhenLockedWithoutTrailer() {
        let withoutTrailer = makeState(makeNominee(trailer: nil), locked: true)
        XCTAssertEqual(withoutTrailer.cardTapAction, .none)

        let blankTrailer = makeState(makeNominee(trailer: "  \n"), locked: true)
        XCTAssertEqual(blankTrailer.cardTapAction, .none)
    }

    func testCardTapPlaysTrailerForLockedWinner() {
        let state = makeState(makeNominee(trailer: "abc"), winner: true, locked: true)
        XCTAssertEqual(state.cardTapAction, .playTrailer)
    }

    func testCardTapSelectsWhenSelectedAndUnlocked() {
        let state = makeState(makeNominee(trailer: "abc"), selected: true, locked: false)
        XCTAssertEqual(state.cardTapAction, .select)
    }

    func testCardAccessibilityLabelWhenSelectable() {
        let state = makeState(makeNominee(title: "Anora", subtitle: "Sean Baker", trailer: "abc"))
        XCTAssertEqual(state.cardAccessibilityLabel, "Anora, Sean Baker")
    }

    func testCardAccessibilityLabelWhenPlayingTrailer() {
        let state = makeState(makeNominee(title: "Anora", subtitle: "Sean Baker", trailer: "abc"), winner: true, locked: true)
        XCTAssertEqual(state.cardAccessibilityLabel, "Play trailer for Anora")
    }

    func testCardAccessibilityLabelWhenNoAction() {
        let state = makeState(makeNominee(title: "Anora", subtitle: "Sean Baker", trailer: nil), winner: true, locked: true)
        XCTAssertEqual(state.cardAccessibilityLabel, "Anora, Sean Baker, Winner")
    }

    func testCardAccessibilityValueWhenPlayingTrailer() {
        let subtitleAndWinner = makeState(makeNominee(subtitle: "Sean Baker", trailer: "abc"), winner: true, locked: true)
        XCTAssertEqual(subtitleAndWinner.cardAccessibilityValue, "Sean Baker, Winner")

        let trimmedSubtitle = makeState(makeNominee(subtitle: "  Sean Baker  ", trailer: "abc"), winner: false, locked: true)
        XCTAssertEqual(trimmedSubtitle.cardAccessibilityValue, "Sean Baker")

        let winnerOnly = makeState(makeNominee(subtitle: nil, trailer: "abc"), winner: true, locked: true)
        XCTAssertEqual(winnerOnly.cardAccessibilityValue, "Winner")

        let neither = makeState(makeNominee(subtitle: nil, trailer: "abc"), winner: false, locked: true)
        XCTAssertNil(neither.cardAccessibilityValue)

        let blankSubtitle = makeState(makeNominee(subtitle: "   ", trailer: "abc"), winner: false, locked: true)
        XCTAssertNil(blankSubtitle.cardAccessibilityValue)
    }

    func testCardAccessibilityValueNilWhenNotPlayingTrailer() {
        let selectable = makeState(makeNominee(subtitle: "Sean Baker", trailer: "abc"), winner: false, locked: false)
        XCTAssertNil(selectable.cardAccessibilityValue)

        let lockedWithoutTrailer = makeState(makeNominee(subtitle: "Sean Baker", trailer: nil), winner: true, locked: true)
        XCTAssertNil(lockedWithoutTrailer.cardAccessibilityValue)
    }

    func testPlayButtonIsAccessibilityElementWhenSelectable() {
        let withTrailer = makeState(makeNominee(trailer: "abc"), locked: false)
        XCTAssertTrue(withTrailer.playButtonIsAccessibilityElement)

        let withoutTrailer = makeState(makeNominee(trailer: nil), locked: false)
        XCTAssertFalse(withoutTrailer.playButtonIsAccessibilityElement)
    }

    func testPlayButtonNotAccessibilityElementWhenCardPlaysTrailer() {
        let withTrailer = makeState(makeNominee(trailer: "abc"), locked: true)
        XCTAssertFalse(withTrailer.playButtonIsAccessibilityElement)

        let withoutTrailer = makeState(makeNominee(trailer: nil), locked: true)
        XCTAssertFalse(withoutTrailer.playButtonIsAccessibilityElement)
    }

    // MARK: - Unpick

    func testSavedPickDefaultsToFalse() {
        let state = makeState(makeNominee())
        XCTAssertFalse(state.isSavedPick)

        let saved = makeState(makeNominee(), savedPick: true)
        XCTAssertTrue(saved.isSavedPick)
    }

    func testTapRemovesUnsavedPick() {
        let state = makeState(makeNominee(), selected: true, locked: false, savedPick: false)
        XCTAssertTrue(state.tapRemovesPick)
    }

    func testTapRemovesSavedPickAfterConfirming() {
        let state = makeState(makeNominee(), selected: true, locked: false, savedPick: true)
        XCTAssertTrue(state.tapRemovesPick)
    }

    func testTapRemovesPickFalseWhenNotSelected() {
        let state = makeState(makeNominee(), selected: false, locked: false)
        XCTAssertFalse(state.tapRemovesPick)

        let savedButNotSelected = makeState(makeNominee(), selected: false, locked: false, savedPick: true)
        XCTAssertFalse(savedButNotSelected.tapRemovesPick)
    }

    func testTapRemovesPickFalseWhenLocked() {
        let state = makeState(makeNominee(), selected: true, locked: true, savedPick: false)
        XCTAssertFalse(state.tapRemovesPick)

        let withTrailer = makeState(makeNominee(trailer: "abc"), selected: true, locked: true, savedPick: false)
        XCTAssertFalse(withTrailer.tapRemovesPick)
    }

    func testHintForRemovablePick() {
        let state = makeState(makeNominee(), selected: true, locked: false, savedPick: false)
        XCTAssertEqual(state.cardAccessibilityHint, "Removes your pick")
    }

    func testHintForSubmittedPick() {
        let state = makeState(makeNominee(), selected: true, locked: false, savedPick: true)
        XCTAssertEqual(state.cardAccessibilityHint, "Asks before removing your submitted pick")
    }

    func testNoHintForLockedSubmittedPick() {
        let state = makeState(makeNominee(), selected: true, locked: true, savedPick: true)
        XCTAssertFalse(state.tapRemovesPick)
        XCTAssertNil(state.cardAccessibilityHint)
    }

    func testNoHintOtherwise() {
        let notSelected = makeState(makeNominee(), selected: false, locked: false)
        XCTAssertNil(notSelected.cardAccessibilityHint)

        let locked = makeState(makeNominee(), selected: true, locked: true)
        XCTAssertNil(locked.cardAccessibilityHint)

        let lockedWithTrailer = makeState(makeNominee(trailer: "abc"), selected: false, locked: true)
        XCTAssertNil(lockedWithTrailer.cardAccessibilityHint)
    }

    func testSelectionPicksAnotherNominee() {
        XCTAssertEqual(NomineePick.selection(afterTapping: "b", current: "a", saved: nil), "b")
        XCTAssertEqual(NomineePick.selection(afterTapping: "b", current: nil, saved: nil), "b")
        XCTAssertEqual(NomineePick.selection(afterTapping: "b", current: "a", saved: "a"), "b")
        XCTAssertEqual(NomineePick.selection(afterTapping: "b", current: "c", saved: "a"), "b")
    }

    func testSelectionClearsUnsavedPickWithNothingSaved() {
        XCTAssertNil(NomineePick.selection(afterTapping: "a", current: "a", saved: nil))
    }

    func testSelectionRevertsToSavedPick() {
        XCTAssertEqual(NomineePick.selection(afterTapping: "b", current: "b", saved: "a"), "a")
    }

    func testSelectionKeepsSavedPickWhenTappedAgain() {
        XCTAssertEqual(NomineePick.selection(afterTapping: "a", current: "a", saved: "a"), "a")
    }

    func testTappingSubmittedPickLeavesSelectionUnchanged() {
        XCTAssertEqual(NomineePick.selection(afterTapping: "a", current: "a", saved: "a"), "a")
    }

    func testTapRemovesSubmittedPickOnlyForTheCurrentSubmittedPick() {
        XCTAssertTrue(NomineePick.tapRemovesSubmittedPick(tappedId: "a", current: "a", saved: "a"))
        // Unsubmitted pick: tapping removes it locally instead.
        XCTAssertFalse(NomineePick.tapRemovesSubmittedPick(tappedId: "a", current: "a", saved: nil))
        // Another nominee: selects it.
        XCTAssertFalse(NomineePick.tapRemovesSubmittedPick(tappedId: "b", current: "a", saved: "a"))
        // A new pick is on top, so tapping the submitted one reselects it.
        XCTAssertFalse(NomineePick.tapRemovesSubmittedPick(tappedId: "a", current: "b", saved: "a"))
        // Tapping the new pick reverts to the submitted one.
        XCTAssertFalse(NomineePick.tapRemovesSubmittedPick(tappedId: "b", current: "b", saved: "a"))
        XCTAssertFalse(NomineePick.tapRemovesSubmittedPick(tappedId: "a", current: nil, saved: nil))
    }

    // MARK: - Locked submitted pick

    func testLockedSubmittedPickShowsButCannotBeTapped() {
        let state = makeState(makeNominee(), selected: true, locked: true, savedPick: true)
        XCTAssertTrue(state.showsSelection)
        XCTAssertEqual(state.border, NomineePosterBorder.selected)
        XCTAssertFalse(state.isSelectable)
        XCTAssertEqual(state.cardTapAction, NomineePosterTapAction.none)
        XCTAssertFalse(state.tapRemovesPick)
        XCTAssertNil(state.cardAccessibilityHint)
    }

    func testLockedSubmittedPickWithTrailerPlaysTrailer() {
        let state = makeState(makeNominee(trailer: "abc"), selected: true, locked: true, savedPick: true)
        XCTAssertTrue(state.showsSelection)
        XCTAssertEqual(state.cardTapAction, NomineePosterTapAction.playTrailer)
        XCTAssertFalse(state.tapRemovesPick)
        XCTAssertNil(state.cardAccessibilityHint)
    }

    // MARK: - Taps while a vote is saving

    func testTapsEnabledOnlyWhenVotingOpenAndNotSaving() {
        XCTAssertTrue(NomineePick.tapsEnabled(canVote: true, isVoting: false))
        XCTAssertFalse(NomineePick.tapsEnabled(canVote: true, isVoting: true))
        XCTAssertFalse(NomineePick.tapsEnabled(canVote: false, isVoting: false))
        XCTAssertFalse(NomineePick.tapsEnabled(canVote: false, isVoting: true))
    }

    // MARK: - Displayed pick

    func testDisplayedHidesPickOnceWinnerAnnounced() {
        XCTAssertNil(NomineePick.displayed(selected: "a", saved: "b", hasWinner: true, canVote: true))
        XCTAssertNil(NomineePick.displayed(selected: "a", saved: "b", hasWinner: true, canVote: false))
        XCTAssertNil(NomineePick.displayed(selected: "b", saved: "b", hasWinner: true, canVote: false))
    }

    func testDisplayedShowsOnlySubmittedPickWhileVotingClosed() {
        XCTAssertEqual(NomineePick.displayed(selected: "a", saved: "b", hasWinner: false, canVote: false), "b")
        XCTAssertEqual(NomineePick.displayed(selected: "b", saved: "b", hasWinner: false, canVote: false), "b")
        XCTAssertNil(NomineePick.displayed(selected: "a", saved: nil, hasWinner: false, canVote: false))
        XCTAssertNil(NomineePick.displayed(selected: nil, saved: nil, hasWinner: false, canVote: false))
    }

    func testDisplayedShowsCurrentPickWhileVotingOpen() {
        XCTAssertEqual(NomineePick.displayed(selected: "a", saved: "b", hasWinner: false, canVote: true), "a")
        XCTAssertEqual(NomineePick.displayed(selected: "a", saved: nil, hasWinner: false, canVote: true), "a")
        XCTAssertEqual(NomineePick.displayed(selected: "b", saved: "b", hasWinner: false, canVote: true), "b")
        XCTAssertNil(NomineePick.displayed(selected: nil, saved: nil, hasWinner: false, canVote: true))
    }

    // MARK: - Pick card and fading

    private func fadeNominee(_ id: String) -> Nominee {
        Nominee(id: id, title: "Nominee " + id, subtitle: nil, imageUrl: "https://image.tmdb.org/t/p/w200/abc.jpg", tmdbId: nil, trailerYouTubeId: nil)
    }

    /// Runs the grid's pick pipeline over nominees "a", "b" and "c". Returns the ids that show the pick card and the ids that fade.
    private func fadeResult(
        selected: String?,
        saved: String?,
        hasWinner: Bool,
        canVote: Bool,
        winnerId: String? = nil
    ) -> (card: Set<String>, dimmed: Set<String>) {
        let ids = ["a", "b", "c"]
        let displayed = NomineePick.displayed(selected: selected, saved: saved, hasWinner: hasWinner, canVote: canVote)
        let showsPick = NomineePick.showsPick(displayed: displayed, nomineeIds: ids)
        var card = Set<String>()
        var dimmed = Set<String>()
        for id in ids {
            let state = NomineePosterCellState(
                nominee: fadeNominee(id),
                isSelected: displayed == id,
                isWinner: id == winnerId,
                isLocked: !canVote,
                gridShowsPick: showsPick
            )
            if state.showsPickCard {
                card.insert(id)
            }
            if state.isDimmed {
                dimmed.insert(id)
            }
        }
        return (card, dimmed)
    }

    func testShowsPickIsFalseWithoutADisplayedPick() {
        XCTAssertFalse(NomineePick.showsPick(displayed: nil, nomineeIds: ["a", "b"]))
        XCTAssertFalse(NomineePick.showsPick(displayed: nil, nomineeIds: []))
    }

    func testShowsPickIsFalseForAnIdNotInTheGrid() {
        XCTAssertFalse(NomineePick.showsPick(displayed: "zzz", nomineeIds: ["a", "b"]))
        XCTAssertFalse(NomineePick.showsPick(displayed: "a", nomineeIds: []))
    }

    func testShowsPickIsTrueForANomineeInTheGrid() {
        XCTAssertTrue(NomineePick.showsPick(displayed: "b", nomineeIds: ["a", "b", "c"]))
    }

    func testPickCardAndDimmingTable() {
        // (name, isSelected, isWinner, isLocked, gridShowsPick) -> (showsPickCard, isDimmed)
        let cases: [(name: String, isSelected: Bool, isWinner: Bool, isLocked: Bool, gridShowsPick: Bool, showsPickCard: Bool, isDimmed: Bool)] = [
            ("no pick shown", false, false, false, false, false, false),
            ("open, this is the pick", true, false, false, true, true, false),
            ("open, another nominee is the pick", false, false, false, true, false, true),
            ("locked, this is the submitted pick", true, false, true, true, true, false),
            ("locked, another nominee is the submitted pick", false, false, true, true, false, true),
            ("winner announced, winner tile", false, true, true, false, false, false),
            ("winner announced, other tile", false, false, true, false, false, false),
            ("winner tile while a pick is shown", false, true, false, true, false, false),
            ("pick that is also the winner", true, true, false, true, false, false),
        ]
        for c in cases {
            let state = NomineePosterCellState(
                nominee: makeNominee(),
                isSelected: c.isSelected,
                isWinner: c.isWinner,
                isLocked: c.isLocked,
                gridShowsPick: c.gridShowsPick
            )
            XCTAssertEqual(state.showsPickCard, c.showsPickCard, "showsPickCard: \(c.name)")
            XCTAssertEqual(state.isDimmed, c.isDimmed, "isDimmed: \(c.name)")
        }
    }

    func testGridShowsPickDefaultsToFalse() {
        let state = NomineePosterCellState(nominee: makeNominee(), isSelected: false, isWinner: false, isLocked: false)
        XCTAssertFalse(state.gridShowsPick)
        XCTAssertFalse(state.isDimmed)
    }

    func testPipelineOpenWithAPickFadesTheOthers() {
        let result = fadeResult(selected: "b", saved: nil, hasWinner: false, canVote: true)
        XCTAssertEqual(result.card, ["b"])
        XCTAssertEqual(result.dimmed, ["a", "c"])
    }

    func testPipelineNotInACompetitionFadesNothing() {
        let result = fadeResult(selected: nil, saved: nil, hasWinner: false, canVote: false)
        XCTAssertEqual(result.card, [])
        XCTAssertEqual(result.dimmed, [])
    }

    func testPipelineLockedShowsTheSubmittedPickNotTheDraft() {
        let result = fadeResult(selected: "c", saved: "b", hasWinner: false, canVote: false)
        XCTAssertEqual(result.card, ["b"])
        XCTAssertEqual(result.dimmed, ["a", "c"])
    }

    func testPipelineWinnerAnnouncedFadesNothing() {
        let result = fadeResult(selected: "b", saved: "b", hasWinner: true, canVote: false, winnerId: "a")
        XCTAssertEqual(result.card, [])
        XCTAssertEqual(result.dimmed, [])
    }

    func testPipelineStalePickFadesNothing() {
        let result = fadeResult(selected: "zzz", saved: nil, hasWinner: false, canVote: true)
        XCTAssertEqual(result.card, [])
        XCTAssertEqual(result.dimmed, [])
    }

    // MARK: - Removing a submitted pick

    func testRemovingOverlayTable() {
        // (name, isSelected, isWinner, isRemoving) -> showsRemovingOverlay
        let cases: [(name: String, isSelected: Bool, isWinner: Bool, isRemoving: Bool, expected: Bool)] = [
            ("picked, removing", true, false, true, true),
            ("picked, not removing", true, false, false, false),
            ("other tile, removing", false, false, true, false),
            ("winner tile, removing", false, true, true, false),
            ("picked winner, removing", true, true, true, false),
        ]
        for c in cases {
            let state = NomineePosterCellState(
                nominee: makeNominee(),
                isSelected: c.isSelected,
                isWinner: c.isWinner,
                isLocked: false,
                isRemoving: c.isRemoving
            )
            XCTAssertEqual(state.showsRemovingOverlay, c.expected, "showsRemovingOverlay: \(c.name)")
        }
    }

    func testRemovingTileShowsRemovingSubtitle() {
        let state = NomineePosterCellState(
            nominee: makeNominee(subtitle: "Digger"),
            isSelected: true,
            isWinner: false,
            isLocked: false,
            isRemoving: true
        )
        XCTAssertEqual(state.displayedSubtitle, "Removing your pick")
        XCTAssertEqual(state.removingAccessibilityValue, "Removing your pick")
    }

    func testRemovingTileWithoutSubtitleStillSaysRemoving() {
        let state = NomineePosterCellState(
            nominee: makeNominee(subtitle: nil),
            isSelected: true,
            isWinner: false,
            isLocked: false,
            isRemoving: true
        )
        XCTAssertEqual(state.displayedSubtitle, "Removing your pick")
    }

    func testNotRemovingKeepsTheSubtitle() {
        let picked = NomineePosterCellState(
            nominee: makeNominee(subtitle: "Digger"),
            isSelected: true,
            isWinner: false,
            isLocked: false
        )
        XCTAssertEqual(picked.displayedSubtitle, "Digger")
        XCTAssertNil(picked.removingAccessibilityValue)

        let unpicked = NomineePosterCellState(
            nominee: makeNominee(subtitle: "Artificial"),
            isSelected: false,
            isWinner: false,
            isLocked: false,
            isRemoving: true
        )
        XCTAssertEqual(unpicked.displayedSubtitle, "Artificial")
    }

    func testPlayButtonHidesOnlyOnTheRemovingTile() {
        let removing = NomineePosterCellState(
            nominee: makeNominee(trailer: "abc"),
            isSelected: true,
            isWinner: false,
            isLocked: false,
            isRemoving: true
        )
        XCTAssertFalse(removing.showsPlayButton)

        let picked = NomineePosterCellState(
            nominee: makeNominee(trailer: "abc"),
            isSelected: true,
            isWinner: false,
            isLocked: false
        )
        XCTAssertTrue(picked.showsPlayButton)

        let unpicked = NomineePosterCellState(
            nominee: makeNominee(trailer: "abc"),
            isSelected: false,
            isWinner: false,
            isLocked: false,
            isRemoving: true
        )
        XCTAssertTrue(unpicked.showsPlayButton)
    }

    func testIsRemovingDefaultsToFalse() {
        let state = makeState(makeNominee(), selected: true)
        XCTAssertFalse(state.isRemoving)
        XCTAssertFalse(state.showsRemovingOverlay)
    }

    func testSubmitButtonContent() {
        // (isVoting, isRemoving, hasSubmittedVote) -> button content
        let cases: [(isVoting: Bool, isRemoving: Bool, hasSubmittedVote: Bool, expected: PickSubmitButtonContent)] = [
            (false, false, false, .text("Submit Prediction")),
            (false, false, true, .text("Update Prediction")),
            (true, false, true, .spinner(label: nil)),
            (true, true, true, .spinner(label: "Removing your pick…")),
            (false, true, true, .spinner(label: "Removing your pick…")),
        ]
        for c in cases {
            let content = PickSheet.submitButton(
                isVoting: c.isVoting,
                isRemoving: c.isRemoving,
                hasSubmittedVote: c.hasSubmittedVote
            )
            XCTAssertEqual(
                content,
                c.expected,
                "submitButton(isVoting: \(c.isVoting), isRemoving: \(c.isRemoving), hasSubmittedVote: \(c.hasSubmittedVote))"
            )
        }
    }

    func testPickRemovedNoticeShowsUntilANewPick() {
        XCTAssertTrue(PickSheet.showsPickRemovedNotice(justRemoved: true, selectedId: nil))
        XCTAssertFalse(PickSheet.showsPickRemovedNotice(justRemoved: true, selectedId: "n2"))
        XCTAssertFalse(PickSheet.showsPickRemovedNotice(justRemoved: false, selectedId: nil))
        XCTAssertFalse(PickSheet.showsPickRemovedNotice(justRemoved: false, selectedId: "n2"))
    }

    func testStaleRemovedVoteIsIgnored() {
        let t = Date(timeIntervalSince1970: 1_000)
        let later = Date(timeIntervalSince1970: 2_000)
        XCTAssertTrue(PickSheet.isStaleRemovedVote(votedAt: t, removedVotedAt: t))
        XCTAssertFalse(PickSheet.isStaleRemovedVote(votedAt: later, removedVotedAt: t))
        XCTAssertFalse(PickSheet.isStaleRemovedVote(votedAt: nil, removedVotedAt: t))
        XCTAssertFalse(PickSheet.isStaleRemovedVote(votedAt: t, removedVotedAt: nil))
        XCTAssertFalse(PickSheet.isStaleRemovedVote(votedAt: nil, removedVotedAt: nil))
    }

    func testRemovalWordingMatchesAndroid() {
        XCTAssertEqual(PickRemovalText.removingSubtitle, "Removing your pick")
        XCTAssertEqual(PickRemovalText.removingButton, "Removing your pick…")
        XCTAssertEqual(PickRemovalText.removedNotice, "Pick removed. You can choose another nominee.")
    }
}
