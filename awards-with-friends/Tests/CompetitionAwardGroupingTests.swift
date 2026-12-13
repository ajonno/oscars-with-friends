import XCTest
@testable import awards_with_friends

// MARK: - Test helpers

/// A competition, reduced to the fields the grouping logic reads.
private struct Comp: Equatable {
    let id: String
    let event: String?
    let year: String
}

/// UTC midnight of the given day. Ceremony dates are stored this way.
private func utc(_ y: Int, _ m: Int, _ d: Int) -> Date {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    return cal.date(from: DateComponents(year: y, month: m, day: d, hour: 0, minute: 0, second: 0))!
}

/// Gregorian calendar in the named time zone.
private func calendar(_ tz: String) -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: tz)!
    return cal
}

/// Noon of the given day in `tz`, plus the calendar for `tz`. Noon keeps the day the same in any zone.
private func today(_ y: Int, _ m: Int, _ d: Int, tz: String = "Australia/Sydney") -> (Date, Calendar) {
    let cal = calendar(tz)
    let noon = cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12, minute: 0, second: 0))!
    return (noon, cal)
}

/// Event names from the shared test table.
private func eventName(_ e: String?) -> String {
    switch e {
    case nil: return "Unknown Event"
    case "ev-oscars"?: return "Oscars"
    case "ev-globes"?: return "Golden Globes"
    case "ev-bafta"?: return "BAFTA"
    case let other?: return other
    }
}

private func keyOf(_ c: Comp) -> AwardKey {
    AwardKey(event: c.event, year: c.year)
}

/// Ceremony fixtures from the shared test table. Dates are UTC midnight.
private enum Cer {
    static let globes27 = AwardCeremony(
        id: "c-globes-27", event: "ev-globes", queryEvent: "ev-globes", year: "2027",
        date: utc(2027, 1, 10), isHidden: false, isComplete: false
    )
    static let oscars27 = AwardCeremony(
        id: "c-oscars-27", event: "ev-oscars", queryEvent: "ev-oscars", year: "2027",
        date: utc(2027, 3, 14), isHidden: false, isComplete: false
    )
    static let oscars26 = AwardCeremony(
        id: "c-oscars-26", event: "ev-oscars", queryEvent: "ev-oscars", year: "2026",
        date: utc(2026, 3, 15), isHidden: false, isComplete: true
    )
    static let bafta27 = AwardCeremony(
        id: "c-bafta-27", event: "ev-bafta", queryEvent: "ev-bafta", year: "2027",
        date: nil, isHidden: false, isComplete: false
    )
    static let oscars27Hidden = AwardCeremony(
        id: "c-oscars-27-hidden", event: "ev-oscars", queryEvent: "ev-oscars", year: "2027",
        date: utc(2027, 3, 20), isHidden: true, isComplete: false
    )
    static let all = [globes27, oscars27, oscars26, bafta27, oscars27Hidden]
}

private let o27a = Comp(id: "o27a", event: "ev-oscars", year: "2027")
private let o27b = Comp(id: "o27b", event: "ev-oscars", year: "2027")
private let g27 = Comp(id: "g27", event: "ev-globes", year: "2027")
private let b27 = Comp(id: "b27", event: "ev-bafta", year: "2027")
private let o26 = Comp(id: "o26", event: "ev-oscars", year: "2026")

final class CompetitionAwardGroupingTests: XCTestCase {

    // MARK: - Helpers

    /// The competitions [o27a, b27, o26, g27, o27b] grouped for today (13 Dec 2026).
    private func groupsForToday() -> [AwardGroup<Comp>] {
        let t = today(2026, 12, 13)
        return CompetitionAwardGrouping.groups(
            for: [o27a, b27, o26, g27, o27b],
            ceremonies: Cer.all,
            today: t.0,
            calendar: t.1,
            key: keyOf,
            name: eventName
        )
    }

    // MARK: - Chips and filtering

    func testChipsAllFirstThenAToZWithCounts() {
        let chips = CompetitionAwardGrouping.chips(
            for: [o27a, g27, o27b, o26],
            event: { $0.event },
            name: eventName
        )
        XCTAssertEqual(chips, [
            AwardChip(filter: .all, title: "All", count: 4),
            AwardChip(filter: .event("ev-globes"), title: "Golden Globes", count: 1),
            AwardChip(filter: .event("ev-oscars"), title: "Oscars", count: 3),
        ])
    }

    func testChipsHiddenWithOnlyOneAward() {
        let oneAward = CompetitionAwardGrouping.chips(
            for: [o27a, o26],
            event: { $0.event },
            name: eventName
        )
        XCTAssertEqual(oneAward, [])

        let empty: [Comp] = []
        let none = CompetitionAwardGrouping.chips(
            for: empty,
            event: { $0.event },
            name: eventName
        )
        XCTAssertEqual(none, [])
    }

    func testChipsIncludeUnknownEvent() {
        let items = [o27a, Comp(id: "x", event: nil, year: "2027")]
        let chips = CompetitionAwardGrouping.chips(
            for: items,
            event: { $0.event },
            name: eventName
        )
        XCTAssertEqual(chips, [
            AwardChip(filter: .all, title: "All", count: 2),
            AwardChip(filter: .event("ev-oscars"), title: "Oscars", count: 1),
            AwardChip(filter: .event(nil), title: "Unknown Event", count: 1),
        ])
    }

    func testChipAccessibilityLabels() {
        XCTAssertEqual(
            AwardChip(filter: .all, title: "All", count: 4).accessibilityLabel,
            "All, 4 competitions"
        )
        XCTAssertEqual(
            AwardChip(filter: .event("ev-globes"), title: "Golden Globes", count: 1).accessibilityLabel,
            "Golden Globes, 1 competition"
        )
    }

    func testEffectiveFilter() {
        let chips = CompetitionAwardGrouping.chips(
            for: [o27a, g27, o27b, o26],
            event: { $0.event },
            name: eventName
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.effectiveFilter(.event("ev-oscars"), chips: chips),
            AwardFilter.event("ev-oscars")
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.effectiveFilter(.event("ev-bafta"), chips: chips),
            AwardFilter.all
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.effectiveFilter(.all, chips: chips),
            AwardFilter.all
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.effectiveFilter(.event("ev-oscars"), chips: []),
            AwardFilter.all
        )
    }

    func testFilterKeepsOrder() {
        let items = [o27a, g27, o27b, o26]
        XCTAssertEqual(
            CompetitionAwardGrouping.filter(items, by: .all, event: { $0.event }),
            items
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.filter(items, by: .event("ev-oscars"), event: { $0.event }),
            [o27a, o27b, o26]
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.filter(items, by: .event(nil), event: { $0.event }),
            []
        )
    }

    // MARK: - Ceremony matching

    func testCeremonyMatchSkipsHiddenAndTrimsYear() {
        let key = AwardKey(event: "ev-oscars", year: " 2027 ")
        XCTAssertEqual(
            CompetitionAwardGrouping.ceremony(for: key, in: Cer.all),
            Cer.oscars27
        )
    }

    func testCeremonyMatchNilEventOrMissing() {
        XCTAssertNil(
            CompetitionAwardGrouping.ceremony(
                for: AwardKey(event: nil, year: "2027"),
                in: Cer.all
            )
        )
        XCTAssertNil(
            CompetitionAwardGrouping.ceremony(
                for: AwardKey(event: "ev-emmys", year: "2027"),
                in: Cer.all
            )
        )
    }

    func testCeremonyMatchLatestDateWinsAndDatedBeatsUndated() {
        let a = AwardCeremony(
            id: "a", event: "ev-x", queryEvent: "ev-x", year: "2027",
            date: utc(2027, 2, 1), isHidden: false, isComplete: false
        )
        let b = AwardCeremony(
            id: "b", event: "ev-x", queryEvent: "ev-x", year: "2027",
            date: utc(2027, 2, 5), isHidden: false, isComplete: false
        )
        let c = AwardCeremony(
            id: "c", event: "ev-x", queryEvent: "ev-x", year: "2027",
            date: nil, isHidden: false, isComplete: false
        )
        let key = AwardKey(event: "ev-x", year: "2027")

        XCTAssertEqual(
            CompetitionAwardGrouping.ceremony(for: key, in: [a, b, c])?.id,
            "b"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.ceremony(for: key, in: [c, a])?.id,
            "a"
        )
    }

    // MARK: - Grouping and sections

    func testGroupsOrderUpcomingThenUndatedThenPast() throws {
        let t = today(2026, 12, 13)
        let groups = CompetitionAwardGrouping.groups(
            for: [o27a, b27, o26, g27, o27b],
            ceremonies: Cer.all,
            today: t.0,
            calendar: t.1,
            key: keyOf,
            name: eventName
        )
        XCTAssertEqual(
            groups.map(\.title),
            ["Golden Globes 2027", "Oscars 2027", "BAFTA 2027", "Oscars 2026"]
        )

        let oscars27Group = try XCTUnwrap(groups.first(where: { $0.title == "Oscars 2027" }))
        XCTAssertEqual(oscars27Group.items, [o27a, o27b])
        XCTAssertEqual(oscars27Group.ceremony, Cer.oscars27)

        let baftaGroup = try XCTUnwrap(groups.first(where: { $0.title == "BAFTA 2027" }))
        XCTAssertEqual(baftaGroup.ceremony, Cer.bafta27)
    }

    func testGroupsPastNewestFirst() {
        let globes26 = AwardCeremony(
            id: "c-globes-26", event: "ev-globes", queryEvent: "ev-globes", year: "2026",
            date: utc(2026, 1, 11), isHidden: false, isComplete: true
        )
        let t = today(2026, 12, 13)
        let groups = CompetitionAwardGrouping.groups(
            for: [Comp(id: "g26", event: "ev-globes", year: "2026"), o26],
            ceremonies: Cer.all + [globes26],
            today: t.0,
            calendar: t.1,
            key: keyOf,
            name: eventName
        )
        XCTAssertEqual(groups.map(\.title), ["Oscars 2026", "Golden Globes 2026"])
    }

    func testGroupsTodayCountsAsUpcomingAndTiesByName() {
        let t1 = AwardCeremony(
            id: "t1", event: "ev-bafta", queryEvent: "ev-bafta", year: "2026",
            date: utc(2026, 12, 13), isHidden: false, isComplete: false
        )
        let t2 = AwardCeremony(
            id: "t2", event: "ev-globes", queryEvent: "ev-globes", year: "2026",
            date: utc(2026, 12, 13), isHidden: false, isComplete: false
        )
        let t3 = AwardCeremony(
            id: "t3", event: "ev-oscars", queryEvent: "ev-oscars", year: "2026",
            date: utc(2026, 12, 20), isHidden: false, isComplete: false
        )
        let items = [
            Comp(id: "oscars", event: "ev-oscars", year: "2026"),
            Comp(id: "globes", event: "ev-globes", year: "2026"),
            Comp(id: "bafta", event: "ev-bafta", year: "2026"),
        ]
        let t = today(2026, 12, 13)
        let groups = CompetitionAwardGrouping.groups(
            for: items,
            ceremonies: [t1, t2, t3],
            today: t.0,
            calendar: t.1,
            key: keyOf,
            name: eventName
        )
        XCTAssertEqual(
            groups.map(\.title),
            ["BAFTA 2026", "Golden Globes 2026", "Oscars 2026"]
        )
    }

    func testGroupWithoutCeremonyIsUndated() throws {
        let emmys = Comp(id: "e", event: "ev-emmys", year: "2027")
        let t = today(2026, 12, 13)
        let groups = CompetitionAwardGrouping.groups(
            for: [emmys, o27a],
            ceremonies: Cer.all,
            today: t.0,
            calendar: t.1,
            key: keyOf,
            name: eventName
        )
        XCTAssertEqual(groups.map(\.title), ["Oscars 2027", "ev-emmys 2027"])

        let emmysGroup = try XCTUnwrap(groups.first(where: { $0.title == "ev-emmys 2027" }))
        XCTAssertNil(emmysGroup.ceremony)
    }

    func testSectionsSplitThisSeasonAndPrevious() {
        let t = today(2026, 12, 13)
        let result = CompetitionAwardGrouping.sections(
            for: groupsForToday(),
            today: t.0,
            calendar: t.1
        )
        XCTAssertEqual(result.currentSeasonYear, 2027)
        XCTAssertEqual(result.current.map(\.title), ["Golden Globes 2027", "Oscars 2027", "BAFTA 2027"])
        XCTAssertEqual(result.previous.count, 1)
        XCTAssertEqual(result.previous.first?.year, 2026)
        XCTAssertEqual(result.previous.first?.items.map(\.title), ["Oscars 2026"])
    }

    func testGroupTitle() {
        let titled = AwardGroup<Comp>(
            key: AwardKey(event: "ev-oscars", year: "2027"),
            name: "Oscars",
            ceremony: nil,
            items: []
        )
        XCTAssertEqual(titled.title, "Oscars 2027")

        let untitled = AwardGroup<Comp>(
            key: AwardKey(event: "ev-oscars", year: ""),
            name: "Oscars",
            ceremony: nil,
            items: []
        )
        XCTAssertEqual(untitled.title, "Oscars")
    }

    // MARK: - Dates and countdown

    func testDaysUntil() {
        let t = today(2026, 12, 13)
        XCTAssertEqual(
            CompetitionAwardGrouping.daysUntil(utc(2027, 1, 10), today: t.0, calendar: t.1),
            28
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.daysUntil(utc(2026, 12, 13), today: t.0, calendar: t.1),
            0
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.daysUntil(utc(2026, 12, 12), today: t.0, calendar: t.1),
            -1
        )
    }

    func testDaysUntilReadsCeremonyInUTCAndTodayInLocalZone() throws {
        // 00:30 on 14 Dec in Sydney is 13 Dec 13:30 UTC. The ceremony is 14 Dec UTC midnight.
        let sydney = calendar("Australia/Sydney")
        let now = try XCTUnwrap(
            sydney.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 0, minute: 30))
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.daysUntil(utc(2026, 12, 14), today: now, calendar: sydney),
            0
        )
    }

    func testCountdownText() {
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 0), "Today")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 1), "Tomorrow")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 2), "in 2 days")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 13), "in 13 days")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 14), "in 2 weeks")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 20), "in 2 weeks")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 21), "in 3 weeks")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 62), "in 8 weeks")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 63), "in 2 months")
        XCTAssertEqual(CompetitionAwardGrouping.countdownText(daysUntil: 91), "in 3 months")
        XCTAssertNil(CompetitionAwardGrouping.countdownText(daysUntil: -1))
    }

    func testDateTextIsUTCAndFixedPattern() {
        let en = Locale(identifier: "en_AU")
        XCTAssertEqual(
            CompetitionAwardGrouping.dateText(utc(2027, 3, 14), locale: en),
            "Sun 14 Mar"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.dateText(utc(2027, 3, 14), locale: Locale(identifier: "en_US")),
            "Sun 14 Mar"
        )
        // 23:30 UTC on 14 Mar is still 14 Mar in UTC, although it is 15 Mar in Sydney.
        let lateUTC = utc(2027, 3, 14).addingTimeInterval(TimeInterval(23 * 3600 + 30 * 60))
        XCTAssertEqual(
            CompetitionAwardGrouping.dateText(lateUTC, locale: en),
            "Sun 14 Mar"
        )
    }

    func testSubtitles() {
        let t = today(2026, 12, 13)
        let en = Locale(identifier: "en_AU")
        XCTAssertEqual(
            CompetitionAwardGrouping.subtitle(for: Cer.globes27, today: t.0, calendar: t.1, locale: en),
            "Sun 10 Jan · in 4 weeks"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.subtitle(for: Cer.oscars27, today: t.0, calendar: t.1, locale: en),
            "Sun 14 Mar · in 3 months"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.subtitle(for: Cer.oscars26, today: t.0, calendar: t.1, locale: en),
            "Sun 15 Mar"
        )
        XCTAssertNil(
            CompetitionAwardGrouping.subtitle(for: Cer.bafta27, today: t.0, calendar: t.1, locale: en)
        )
        XCTAssertNil(
            CompetitionAwardGrouping.subtitle(for: nil, today: t.0, calendar: t.1, locale: en)
        )
    }

    func testSubtitleOnTheDay() {
        let sameDay = AwardCeremony(
            id: "today", event: "ev-globes", queryEvent: "ev-globes", year: "2026",
            date: utc(2026, 12, 13), isHidden: false, isComplete: false
        )
        let t = today(2026, 12, 13)
        XCTAssertEqual(
            CompetitionAwardGrouping.subtitle(
                for: sameDay,
                today: t.0,
                calendar: t.1,
                locale: Locale(identifier: "en_AU")
            ),
            "Sun 13 Dec · Today"
        )
    }

    // MARK: - Links and text

    func testLinkKinds() {
        let t = today(2026, 12, 13)
        let past = AwardCeremony(
            id: "p", event: "ev-x", queryEvent: "ev-x", year: "2026",
            date: utc(2026, 12, 1), isHidden: false, isComplete: false
        )
        let dueToday = AwardCeremony(
            id: "d", event: "ev-x", queryEvent: "ev-x", year: "2026",
            date: utc(2026, 12, 13), isHidden: false, isComplete: false
        )

        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: nil, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.none
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: Cer.oscars27, allInactive: true, today: t.0, calendar: t.1),
            AwardLink.none
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: Cer.oscars26, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.results
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: past, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.results
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: Cer.oscars27, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.picks
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: Cer.bafta27, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.picks
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.link(for: dueToday, allInactive: false, today: t.0, calendar: t.1),
            AwardLink.picks
        )
    }

    func testPickedCount() {
        XCTAssertEqual(
            CompetitionAwardGrouping.pickedCount(
                categoryIds: ["a", "b", "c"],
                votedCategoryIds: ["a", "c", "z"]
            ),
            2
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.pickedCount(categoryIds: [], votedCategoryIds: ["a"]),
            0
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.pickedCount(categoryIds: ["a"], votedCategoryIds: []),
            0
        )
    }

    func testPicksText() {
        XCTAssertEqual(CompetitionAwardGrouping.picksText(picked: 9, total: 27), "Picks 9/27")
        XCTAssertEqual(CompetitionAwardGrouping.picksText(picked: 0, total: 24), "Picks 0/24")
        XCTAssertEqual(CompetitionAwardGrouping.picksText(picked: nil, total: nil), "Picks")
        XCTAssertEqual(CompetitionAwardGrouping.picksText(picked: 0, total: 0), "Picks")
        XCTAssertEqual(CompetitionAwardGrouping.picksText(picked: 5, total: nil), "Picks")
    }

    func testLinkAccessibilityLabels() {
        XCTAssertEqual(
            CompetitionAwardGrouping.linkAccessibilityLabel(
                .picks, picked: 9, total: 27, awardTitle: "Oscars 2027"
            ),
            "Your picks for Oscars 2027: 9 of 27. Opens the ceremony."
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.linkAccessibilityLabel(
                .picks, picked: nil, total: nil, awardTitle: "Oscars 2027"
            ),
            "Your picks for Oscars 2027. Opens the ceremony."
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.linkAccessibilityLabel(
                .results, picked: nil, total: nil, awardTitle: "Oscars 2026"
            ),
            "Results for Oscars 2026. Opens the ceremony."
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.linkAccessibilityLabel(
                .none, picked: nil, total: nil, awardTitle: "Oscars 2027"
            ),
            ""
        )
    }

    func testCountsAndRowDetail() {
        XCTAssertEqual(CompetitionAwardGrouping.competitionCountText(1), "1 competition")
        XCTAssertEqual(CompetitionAwardGrouping.competitionCountText(5), "5 competitions")
        XCTAssertEqual(
            CompetitionAwardGrouping.rowDetail(participantCount: 1, isOwner: true),
            "1 player · Yours"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.rowDetail(participantCount: 12, isOwner: false),
            "12 players · Joined"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.rowDetail(participantCount: 0, isOwner: true),
            "0 players · Yours"
        )
    }

    func testInviteCodeText() {
        XCTAssertEqual(CompetitionAwardGrouping.inviteCodeText("K7QW2P"), "Code K7QW2P")
        XCTAssertEqual(
            CompetitionAwardGrouping.inviteCodeAccessibilityLabel("K7QW2P"),
            "Invite code K7QW2P. Opens copy and share."
        )
    }

    func testEmptySeasonText() {
        XCTAssertEqual(
            CompetitionAwardGrouping.emptySeasonTitle(year: 2027, filterName: nil),
            "Nothing for 2027 yet"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.emptySeasonTitle(year: 2027, filterName: "Oscars"),
            "No Oscars competitions for 2027 yet"
        )
        XCTAssertEqual(
            CompetitionAwardGrouping.emptySeasonMessage,
            "Create a competition or join one with an invite code."
        )
        XCTAssertEqual(CompetitionAwardGrouping.resultsText, "Results")
        XCTAssertEqual(CompetitionAwardGrouping.allChipTitle, "All")
        XCTAssertEqual(CompetitionAwardGrouping.unknownEventName, "Unknown Event")
    }
}

final class EqualColumnsOrStackLayoutTests: XCTestCase {

    func testEmptyIsNotSideBySide() {
        XCTAssertFalse(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [], width: 343, spacing: 10))
    }

    func testBothFitHalfWidth() {
        XCTAssertTrue(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [150, 140], width: 343, spacing: 10))
    }

    func testOneTooWideStacks() {
        XCTAssertFalse(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [170, 140], width: 343, spacing: 10))
    }

    func testExactColumnWidthFits() {
        XCTAssertTrue(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [166.5, 100], width: 343, spacing: 10))
    }

    func testRoundingAllowance() {
        XCTAssertTrue(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [166.9, 100], width: 343, spacing: 10))
        XCTAssertFalse(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [167.1, 100], width: 343, spacing: 10))
    }

    func testSingleSubviewUsesFullWidth() {
        XCTAssertTrue(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [300], width: 343, spacing: 10))
        XCTAssertFalse(EqualColumnsOrStackLayout.fitsSideBySide(idealWidths: [350], width: 343, spacing: 10))
    }
}
