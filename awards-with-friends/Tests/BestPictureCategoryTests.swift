import XCTest
@testable import awards_with_friends

final class BestPictureCategoryTests: XCTestCase {

    // MARK: - Names list

    func testNamesList() {
        XCTAssertEqual(
            BestPictureCategory.names,
            [
                "Best Picture",
                "Best Motion Picture \u{2013} Drama",
                "Best Motion Picture \u{2013} Musical or Comedy",
                "Best Film",
            ]
        )
    }

    // MARK: - Matches the real DEV category names

    func testMatchesExactDevNames() {
        let names = [
            // Oscars and Critics Choice
            "Best Picture",
            // Golden Globes
            "Best Motion Picture \u{2013} Drama",
            "Best Motion Picture \u{2013} Musical or Comedy",
            // BAFTA
            "Best Film",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Ignores case and whitespace

    func testMatchesIgnoringCaseAndWhitespace() {
        let names = [
            "best picture",
            "BEST PICTURE",
            "  Best   Picture \n",
            "Best\u{00A0}Picture",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Accepts any dash style

    func testMatchesAnyDashStyle() {
        let names = [
            "Best Motion Picture - Drama",
            "Best Motion Picture \u{2014} Drama",
            "Best Motion Picture\u{2013}Drama",
            "Best Motion Picture -Musical or Comedy",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Does not match other film categories

    func testDoesNotMatchOtherFilmCategories() {
        let names = [
            "Best Motion Picture \u{2013} Animated",
            "Best Motion Picture \u{2013} Non-English Language",
            "Best Director \u{2013} Motion Picture",
            "Best Female Actor in a Motion Picture \u{2013} Drama",
            "Outstanding British Film",
            "Film Not in the English Language",
            "Animated Film",
            "British Short Film",
            "Best Short Film",
            "Best Animated Feature",
            "Best Foreign Language Film",
            "Animated Feature Film",
            "International Feature Film",
            "Outstanding Producer of Theatrical Motion Pictures",
            "Outstanding Performance by a Cast in a Motion Picture",
            "Best Actor",
            "Directing",
        ]
        for name in names {
            XCTAssertFalse(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Does not match partial or empty names

    func testDoesNotMatchPartialOrEmpty() {
        let names = [
            "",
            "Best",
            "Picture",
            "Best Pictures",
            "The Best Picture",
            "Best Picture Award",
        ]
        for name in names {
            XCTAssertFalse(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Normalized form

    func testNormalizedExamples() {
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture \u{2013} Drama"),
            "best motion picture - drama"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("  BEST   picture\n"),
            "best picture"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture\u{2014}Drama"),
            "best motion picture - drama"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture - Non-English Language"),
            "best motion picture - non - english language"
        )
        XCTAssertEqual(BestPictureCategory.normalized(""), "")
    }
}

final class CategoryListStateTests: XCTestCase {

    private let inComp = CategoryListContext(inCompetition: true, canVote: true)
    private let closedComp = CategoryListContext(inCompetition: true, canVote: false)
    private let noComp = CategoryListContext(inCompetition: false, canVote: false)

    private func nominee(_ id: String, _ title: String, _ subtitle: String? = nil, image: String = "") -> Nominee {
        Nominee(id: id, title: title, subtitle: subtitle, imageUrl: image, tmdbId: nil)
    }

    private let hamnet = Nominee(id: "hamnet", title: "Hamnet", subtitle: nil, imageUrl: "https://image.tmdb.org/t/p/w200/hamnet.jpg", tmdbId: nil)
    private let sinners = Nominee(id: "sinners", title: "Sinners", subtitle: nil, imageUrl: "https://image.tmdb.org/t/p/w200/sinners.jpg", tmdbId: nil)
    private let jordan = Nominee(id: "jordan", title: "Michael B. Jordan", subtitle: "Sinners", imageUrl: "", tmdbId: nil)
    private let stellan = Nominee(id: "stellan", title: "Stellan Skarsg\u{00E5}rd", subtitle: "  Sentimental Value  ", imageUrl: "https://image.tmdb.org/t/p/w200/stellan.jpg", tmdbId: nil)

    private func item(
        _ id: String = "c1",
        name: String = "Best Motion Picture \u{2013} Drama",
        nominees: [Nominee]? = nil,
        locked: Bool = false,
        correct: [String] = [],
        voted: String? = nil
    ) -> CategoryListItem {
        CategoryListItem(
            id: id,
            name: name,
            nominees: nominees ?? [hamnet, sinners, jordan, stellan],
            isLocked: locked,
            correctNomineeIds: correct,
            votedNomineeId: voted
        )
    }

    /// Seven categories that together cover every filter and status.
    private var sevenItems: [CategoryListItem] {
        [
            item("a"),
            item("b", voted: "hamnet"),
            item("c", locked: true, voted: "hamnet"),
            item("d", locked: true),
            item("e", correct: ["hamnet"], voted: "hamnet"),
            item("f", correct: ["hamnet"], voted: "sinners"),
            item("g", correct: ["hamnet"]),
        ]
    }

    // MARK: - Status

    func testOpenNoPickIsToPick() {
        XCTAssertEqual(CategoryListLogic.status(for: item(), context: inComp), .toPick)
    }

    func testOpenWithPickIsPicked() {
        XCTAssertEqual(CategoryListLogic.status(for: item(voted: "hamnet"), context: inComp), .picked)
    }

    func testLockedWithAndWithoutPick() {
        XCTAssertEqual(CategoryListLogic.status(for: item(locked: true, voted: "hamnet"), context: inComp), .lockedPicked)
        XCTAssertEqual(CategoryListLogic.status(for: item(locked: true), context: inComp), .lockedNoPick)
    }

    func testClosedCompetitionTreatsOpenCategoryAsLocked() {
        XCTAssertEqual(CategoryListLogic.status(for: item(), context: closedComp), .lockedNoPick)
        XCTAssertEqual(CategoryListLogic.status(for: item(voted: "hamnet"), context: closedComp), .lockedPicked)
    }

    func testResults() {
        XCTAssertEqual(CategoryListLogic.status(for: item(correct: ["hamnet"], voted: "hamnet"), context: inComp), .correct)
        XCTAssertEqual(CategoryListLogic.status(for: item(correct: ["hamnet"], voted: "sinners"), context: inComp), .incorrect)
        XCTAssertEqual(CategoryListLogic.status(for: item(correct: ["hamnet"]), context: inComp), .decided)
    }

    func testTieCountsEitherWinnerAsCorrect() {
        XCTAssertEqual(
            CategoryListLogic.status(for: item(correct: ["hamnet", "sinners"], voted: "sinners"), context: inComp),
            .correct
        )
    }

    func testNotInCompetitionIgnoresVotes() {
        XCTAssertEqual(CategoryListLogic.status(for: item(voted: "hamnet"), context: noComp), .open)
        XCTAssertEqual(CategoryListLogic.status(for: item(locked: true), context: noComp), .locked)
        XCTAssertEqual(CategoryListLogic.status(for: item(correct: ["hamnet"], voted: "hamnet"), context: noComp), .decided)
    }

    func testPillToneAndGlyphForEveryStatus() {
        let table: [(CategoryListStatus, String, CategoryStatusTone, CategoryStatusGlyph)] = [
            (.toPick, "To pick", .blue, .plus),
            (.picked, "Picked", .green, .check),
            (.lockedPicked, "Locked", .orange, .lock),
            (.lockedNoPick, "Locked", .orange, .lock),
            (.correct, "Correct", .gold, .trophy),
            (.incorrect, "Incorrect", .red, .xmark),
            (.decided, "Decided", .grey, .trophy),
            (.open, "Open", .grey, .dash),
            (.locked, "Locked", .grey, .lock),
        ]
        XCTAssertEqual(table.count, CategoryListStatus.allCases.count)
        for (status, label, tone, glyph) in table {
            XCTAssertEqual(CategoryListLogic.pillLabel(for: status), label, "pill for \(status)")
            XCTAssertEqual(CategoryListLogic.tone(for: status), tone, "tone for \(status)")
            XCTAssertEqual(CategoryListLogic.glyph(for: status), glyph, "glyph for \(status)")
        }
    }

    // MARK: - Row state

    func testPickedRow() {
        let row = CategoryRowState(item: item(voted: "stellan"), context: inComp)
        XCTAssertEqual(row.line, "Your pick: Stellan Skarsg\u{00E5}rd")
        XCTAssertEqual(row.detail, "Sentimental Value")
        XCTAssertEqual(row.poster, .image(URL(string: "https://image.tmdb.org/t/p/w200/stellan.jpg")!))
        XCTAssertEqual(
            row.accessibilityLabel,
            "Best Motion Picture \u{2013} Drama, Picked, Your pick: Stellan Skarsg\u{00E5}rd, Sentimental Value"
        )
    }

    func testPickWithMissingNominee() {
        let row = CategoryRowState(item: item(voted: "gone"), context: inComp)
        XCTAssertEqual(row.status, .picked)
        XCTAssertEqual(row.line, "Pick made")
        XCTAssertNil(row.detail)
        XCTAssertEqual(row.poster, .empty)
    }

    func testIncorrectRowShowsWinnerAndPick() {
        let row = CategoryRowState(item: item(correct: ["sinners"], voted: "hamnet"), context: inComp)
        XCTAssertEqual(row.line, "Winner: Sinners")
        XCTAssertEqual(row.detail, "Your pick: Hamnet")
        XCTAssertEqual(row.poster, .image(URL(string: "https://image.tmdb.org/t/p/w200/hamnet.jpg")!))
    }

    func testCorrectRowWithoutImageShowsLetter() {
        let row = CategoryRowState(item: item(correct: ["jordan"], voted: "jordan"), context: inComp)
        XCTAssertEqual(row.line, "Winner: Michael B. Jordan")
        XCTAssertEqual(row.detail, "Sinners")
        XCTAssertEqual(row.poster, .letter(CategoryPosterLetter(letter: "S", colorIndex: 0)))
    }

    func testDecidedTie() {
        let row = CategoryRowState(item: item(correct: ["hamnet", "sinners"]), context: inComp)
        XCTAssertEqual(row.status, .decided)
        XCTAssertEqual(row.line, "Winners: Hamnet, Sinners")
        XCTAssertNil(row.detail)
        XCTAssertEqual(row.poster, .image(URL(string: "https://image.tmdb.org/t/p/w200/hamnet.jpg")!))
    }

    func testDecidedWithUnknownWinner() {
        let row = CategoryRowState(item: item(correct: ["nobody"]), context: inComp)
        XCTAssertEqual(row.status, .decided)
        XCTAssertEqual(row.line, "Winner announced")
        XCTAssertNil(row.detail)
        XCTAssertEqual(row.poster, .empty)
    }

    func testToPickRowCountsNominees() {
        let row = CategoryRowState(item: item(), context: inComp)
        XCTAssertEqual(row.line, "4 nominees")
        XCTAssertNil(row.detail)
        XCTAssertEqual(row.poster, .empty)
        XCTAssertEqual(row.accessibilityLabel, "Best Motion Picture \u{2013} Drama, To pick, 4 nominees")

        let single = CategoryRowState(item: item(nominees: [hamnet]), context: inComp)
        XCTAssertEqual(single.line, "1 nominee")
    }

    func testLockedNoPickRowSaysLockedAndNoPickMade() {
        let row = CategoryRowState(item: item(locked: true), context: inComp)
        XCTAssertEqual(row.status, .lockedNoPick)
        XCTAssertEqual(row.pillLabel, "Locked")
        XCTAssertEqual(row.tone, .orange)
        XCTAssertEqual(row.glyph, .lock)
        XCTAssertEqual(row.line, "No pick made")
        XCTAssertNil(row.detail)
        XCTAssertEqual(row.poster, .empty)
        XCTAssertEqual(row.accessibilityLabel, "Best Motion Picture \u{2013} Drama, Locked, No pick made")

        let closed = CategoryRowState(item: item(), context: closedComp)
        XCTAssertEqual(closed.status, .lockedNoPick)
        XCTAssertEqual(closed.pillLabel, "Locked")
        XCTAssertEqual(closed.line, "No pick made")

        let outside = CategoryRowState(item: item(locked: true), context: noComp)
        XCTAssertEqual(outside.status, .locked)
        XCTAssertEqual(outside.pillLabel, "Locked")
        XCTAssertEqual(outside.tone, .grey)
        XCTAssertEqual(outside.line, "4 nominees")
    }

    func testImageURLRules() {
        XCTAssertNil(CategoryListLogic.imageURL(for: nominee("x", "X", image: "ftp://x/y.jpg")))
        XCTAssertNil(CategoryListLogic.imageURL(for: nominee("x", "X", image: "   ")))
        XCTAssertNil(CategoryListLogic.imageURL(for: nominee("x", "X", image: "")))
        XCTAssertNotNil(CategoryListLogic.imageURL(for: nominee("x", "X", image: "HTTPS://image.tmdb.org/a.jpg")))
        XCTAssertEqual(
            CategoryListLogic.imageURL(for: nominee("x", "X", image: " https://image.tmdb.org/a.jpg ")),
            URL(string: "https://image.tmdb.org/a.jpg")
        )
    }

    func testPosterLetters() {
        let cases: [(Nominee, CategoryPosterLetter)] = [
            (nominee("h", "Hamnet"), CategoryPosterLetter(letter: "H", colorIndex: 3)),
            (nominee("j", "Michael B. Jordan", "Sinners"), CategoryPosterLetter(letter: "S", colorIndex: 0)),
            (nominee("g", "\"Golden\"", "KPop Demon Hunters"), CategoryPosterLetter(letter: "K", colorIndex: 0)),
            (nominee("p", "The Pitt"), CategoryPosterLetter(letter: "P", colorIndex: 6)),
            (nominee("c", "A Complete Unknown"), CategoryPosterLetter(letter: "C", colorIndex: 3)),
            (nominee("e", ""), CategoryPosterLetter(letter: "?", colorIndex: 0)),
            (nominee("e", "Emilia P\u{00E9}rez", "  "), CategoryPosterLetter(letter: "E", colorIndex: 3)),
            (nominee("d", "\u{201C}Dreams as One\u{201D}"), CategoryPosterLetter(letter: "D", colorIndex: 1)),
            (nominee("a", "Anora", ""), CategoryPosterLetter(letter: "A", colorIndex: 3)),
        ]
        for (sample, expected) in cases {
            XCTAssertEqual(CategoryListLogic.posterLetter(for: sample), expected, "title: \(sample.title)")
        }
    }

    // MARK: - Filters

    func testFilterCountsAndMembership() {
        let items = sevenItems
        XCTAssertEqual(CategoryListLogic.count(.all, items: items, context: inComp), 7)
        XCTAssertEqual(CategoryListLogic.count(.toPick, items: items, context: inComp), 1)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, context: inComp), 4)
        XCTAssertEqual(CategoryListLogic.count(.locked, items: items, context: inComp), 2)
        XCTAssertEqual(CategoryListLogic.count(.results, items: items, context: inComp), 3)

        XCTAssertEqual(CategoryListLogic.count(.toPick, items: items, context: closedComp), 0)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, context: closedComp), 4)
        XCTAssertEqual(CategoryListLogic.count(.locked, items: items, context: closedComp), 4)
        XCTAssertEqual(CategoryListLogic.count(.results, items: items, context: closedComp), 3)

        XCTAssertEqual(CategoryListLogic.count(.toPick, items: items, context: noComp), 0)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, context: noComp), 0)
        XCTAssertEqual(CategoryListLogic.count(.locked, items: items, context: noComp), 2)
        XCTAssertEqual(CategoryListLogic.count(.results, items: items, context: noComp), 3)

        XCTAssertEqual(items.filter { CategoryListLogic.matches(.toPick, item: $0, context: inComp) }.map(\.id), ["a"])
        XCTAssertEqual(items.filter { CategoryListLogic.matches(.picked, item: $0, context: inComp) }.map(\.id), ["b", "c", "e", "f"])
        XCTAssertEqual(items.filter { CategoryListLogic.matches(.locked, item: $0, context: inComp) }.map(\.id), ["c", "d"])
        XCTAssertEqual(items.filter { CategoryListLogic.matches(.results, item: $0, context: inComp) }.map(\.id), ["e", "f", "g"])
    }

    func testFilterCountsFollowSearchQuery() {
        let items = [
            item("p1", name: "Best Motion Picture \u{2013} Drama", voted: "hamnet"),
            item("p2", name: "Best Male Actor in a Motion Picture \u{2013} Drama", voted: "hamnet"),
            item("p3", name: "Best Female Actor in a Motion Picture \u{2013} Drama", voted: "sinners"),
            item("p4", name: "Best Motion Picture \u{2013} Musical or Comedy", voted: "sinners"),
            item("t1", name: "Best Supporting Female Actor"),
            item("l1", name: "Best Director", locked: true),
        ]

        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, context: inComp), 4)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, query: "", context: inComp), 4)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, query: "actor", context: inComp), 2)
        XCTAssertEqual(CategoryListLogic.count(.all, items: items, query: "actor", context: inComp), 3)
        XCTAssertEqual(CategoryListLogic.count(.toPick, items: items, query: "actor", context: inComp), 1)
        XCTAssertEqual(CategoryListLogic.count(.locked, items: items, query: "actor", context: inComp), 0)
        XCTAssertEqual(CategoryListLogic.count(.locked, items: items, query: "director", context: inComp), 1)
        XCTAssertEqual(CategoryListLogic.count(.picked, items: items, query: "  ACTOR ", context: inComp), 2)
        XCTAssertEqual(CategoryListLogic.count(.all, items: items, query: "skarsgard", context: inComp), 6)

        for filter in CategoryListFilter.allCases {
            XCTAssertEqual(CategoryListLogic.count(filter, items: items, query: "zzz", context: inComp), 0, "filter \(filter)")
        }

        for filter in CategoryListFilter.allCases {
            for query in ["", "actor", "director", "zzz"] {
                XCTAssertEqual(
                    CategoryListLogic.count(filter, items: items, query: query, context: inComp),
                    CategoryListLogic.visibleItems(items, filter: filter, query: query, context: inComp).count,
                    "filter \(filter) query \(query)"
                )
            }
        }
    }

    func testVisibleFilters() {
        XCTAssertEqual(
            CategoryListLogic.visibleFilters(items: sevenItems, selected: .all, context: inComp),
            [.all, .toPick, .picked, .locked, .results]
        )
        XCTAssertEqual(
            CategoryListLogic.visibleFilters(items: sevenItems, selected: .all, context: noComp),
            [.all, .locked, .results]
        )
        XCTAssertEqual(
            CategoryListLogic.visibleFilters(items: [item("a")], selected: .all, context: inComp),
            [.all, .toPick]
        )
        XCTAssertEqual(
            CategoryListLogic.visibleFilters(items: [item("a")], selected: .results, context: inComp),
            [.all, .toPick, .results]
        )
    }

    // MARK: - Search

    func testSearchFoldsCaseAndAccents() {
        let sample = item()
        for query in ["skarsgard", "SKARSG\u{00C5}RD", "  sinners  ", "sentimental", "drama", ""] {
            XCTAssertTrue(CategoryListLogic.matchesSearch(query, item: sample), "query: \(query)")
        }
        XCTAssertFalse(CategoryListLogic.matchesSearch("zzz", item: sample))

        let scored = item(nominees: [nominee("g", "Ludwig G\u{00F6}ransson")])
        XCTAssertTrue(CategoryListLogic.matchesSearch("goransson", item: scored))
    }

    func testNormalize() {
        XCTAssertEqual(CategoryListLogic.normalize("  \u{00C9}milia P\u{00C9}REZ "), "emilia perez")
    }

    func testVisibleItemsCombinesFilterAndSearch() {
        let items = [
            item("a", name: "Best Score", nominees: [sinners]),
            item("b", name: "Best Song", nominees: [hamnet], voted: "hamnet"),
            item("c", name: "Best Director", nominees: [sinners], voted: "sinners"),
        ]
        XCTAssertEqual(
            CategoryListLogic.visibleItems(items, filter: .picked, query: "sinners", context: inComp).map(\.id),
            ["c"]
        )
        XCTAssertEqual(
            CategoryListLogic.visibleItems(items, filter: .all, query: "sinners", context: inComp).map(\.id),
            ["a", "c"]
        )
        XCTAssertEqual(
            CategoryListLogic.visibleItems(items, filter: .toPick, query: "", context: inComp).map(\.id),
            ["a"]
        )
    }

    // MARK: - Summary and text

    func testSummary() {
        let summary = CategoryListSummary(items: sevenItems, context: inComp)
        XCTAssertEqual(summary.pickedCount, 4)
        XCTAssertEqual(summary.total, 7)
        XCTAssertEqual(summary.decidedWithPick, 2)
        XCTAssertEqual(summary.correctCount, 1)
        XCTAssertEqual(summary.pickedText, "4 of 7 picked")
        XCTAssertEqual(summary.correctText, "1 of 2 correct")
        XCTAssertEqual(summary.fraction, 4.0 / 7.0, accuracy: 0.0001)
    }

    func testSummaryWithoutDecidedPicks() {
        let summary = CategoryListSummary(items: [item("a"), item("b", voted: "hamnet")], context: inComp)
        XCTAssertNil(summary.correctText)
        XCTAssertEqual(CategoryListSummary(items: [], context: inComp).fraction, 0)
    }

    func testHeaderSubtitle() {
        XCTAssertEqual(CategoryListLogic.headerSubtitle(items: sevenItems, context: inComp), "4 of 7 picked")
        XCTAssertEqual(CategoryListLogic.headerSubtitle(items: sevenItems, context: noComp), "7 categories")
        XCTAssertEqual(CategoryListLogic.headerSubtitle(items: [item("a")], context: noComp), "1 category")
    }

    func testEmptyStateText() {
        XCTAssertEqual(CategoryListLogic.emptyTitle(query: "sinners", filter: .all), "No matches")
        XCTAssertEqual(CategoryListLogic.emptyTitle(query: "", filter: .toPick), "All picked")
        XCTAssertEqual(CategoryListLogic.emptyTitle(query: "  ", filter: .results), "Nothing here yet")

        XCTAssertEqual(
            CategoryListLogic.emptyMessage(query: " emmy ", filter: .all),
            "No category or nominee matches \u{201C}emmy\u{201D}."
        )
        XCTAssertEqual(
            CategoryListLogic.emptyMessage(query: "emmy", filter: .toPick),
            "No category or nominee matches \u{201C}emmy\u{201D} in To pick."
        )
        XCTAssertEqual(
            CategoryListLogic.emptyMessage(query: "", filter: .toPick),
            "You have a pick in every open category."
        )
        XCTAssertEqual(
            CategoryListLogic.emptyMessage(query: "", filter: .locked),
            "No categories in Locked yet."
        )
    }

    func testCompetitionLinkText() {
        XCTAssertEqual(CategoryListLogic.competitionLinkText(openCompetitionCount: 0), "View your competitions")
        XCTAssertEqual(CategoryListLogic.competitionLinkText(openCompetitionCount: -1), "View your competitions")
        XCTAssertEqual(CategoryListLogic.competitionLinkText(openCompetitionCount: 1), "Voting in 1 competition")
        XCTAssertEqual(CategoryListLogic.competitionLinkText(openCompetitionCount: 3), "Voting in 3 competitions")
    }

    // MARK: - Contrast (WCAG AA 4.5:1)

    func testToneTextPassesAAOnCardAndTint() {
        let card = CategoryListPalette.card
        for tone in CategoryStatusTone.allCases {
            let pair = CategoryListPalette.tone(tone)
            let lightTint = CategoryListPalette.blend(pair.light, alpha: CategoryListPalette.tintAlphaLight, over: card.light)
            let darkTint = CategoryListPalette.blend(pair.dark, alpha: CategoryListPalette.tintAlphaDark, over: card.dark)

            let ratios: [(String, Double)] = [
                ("light on card", CategoryListPalette.contrastRatio(pair.light, card.light)),
                ("light on light tint", CategoryListPalette.contrastRatio(pair.light, lightTint)),
                ("dark on card", CategoryListPalette.contrastRatio(pair.dark, card.dark)),
                ("dark on dark tint", CategoryListPalette.contrastRatio(pair.dark, darkTint)),
            ]
            for (name, ratio) in ratios {
                XCTAssertTrue(ratio >= 4.5, "tone \(tone), \(name): ratio \(ratio)")
            }
        }
    }

    func testTextColoursPassAA() {
        let page = CategoryListPalette.page
        let card = CategoryListPalette.card
        let accent = CategoryListPalette.accent
        let secondary = CategoryListPalette.secondaryText
        let onAccent = CategoryListPalette.onAccent

        let ratios: [(String, Double)] = [
            ("secondary light on card", CategoryListPalette.contrastRatio(secondary.light, card.light)),
            ("secondary light on page", CategoryListPalette.contrastRatio(secondary.light, page.light)),
            ("secondary dark on card", CategoryListPalette.contrastRatio(secondary.dark, card.dark)),
            ("secondary dark on page", CategoryListPalette.contrastRatio(secondary.dark, page.dark)),
            ("accent light on card", CategoryListPalette.contrastRatio(accent.light, card.light)),
            ("accent light on page", CategoryListPalette.contrastRatio(accent.light, page.light)),
            ("accent dark on card", CategoryListPalette.contrastRatio(accent.dark, card.dark)),
            ("onAccent light on accent light", CategoryListPalette.contrastRatio(onAccent.light, accent.light)),
            ("onAccent dark on accent dark", CategoryListPalette.contrastRatio(onAccent.dark, accent.dark)),
        ]
        for (name, ratio) in ratios {
            XCTAssertTrue(ratio >= 4.5, "\(name): ratio \(ratio)")
        }
    }

    func testWhiteLetterPassesAAOnEveryPosterTile() {
        XCTAssertEqual(CategoryListPalette.posterTiles.count, 8)
        for tile in CategoryListPalette.posterTiles {
            let ratio = CategoryListPalette.contrastRatio(0xFFFFFF, tile)
            XCTAssertTrue(ratio >= 4.5, "tile 0x\(String(tile, radix: 16)): ratio \(ratio)")
        }
    }
}
