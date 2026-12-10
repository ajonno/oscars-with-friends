import XCTest
@testable import awards_with_friends

// MARK: - Test helpers

private struct Item: Equatable {
    let name: String
    let date: Date?
    let year: String?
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

/// Named sample ceremonies from the shared test table.
private enum Sample {
    static let a = Item(name: "A", date: utc(2027, 3, 14), year: nil)
    static let b = Item(name: "B", date: utc(2027, 1, 10), year: nil)
    static let c = Item(name: "C", date: utc(2026, 3, 15), year: nil)
    static let d = Item(name: "D", date: utc(2026, 1, 11), year: nil)
    static let e = Item(name: "E", date: utc(2025, 3, 2), year: nil)
    static let f = Item(name: "F", date: utc(2024, 3, 10), year: nil)
    static let x = Item(name: "X", date: utc(2026, 9, 20), year: nil)
}

final class CeremonyYearGroupingTests: XCTestCase {

    // MARK: - Helpers

    private func sections(_ items: [Item], today: (Date, Calendar)) -> CeremonyYearSections<Item> {
        CeremonyYearGrouping.sections(
            for: items,
            today: today.0,
            calendar: today.1,
            date: { $0.date },
            fallbackYear: { $0.year }
        )
    }

    private func assertSections(
        _ result: CeremonyYearSections<Item>,
        season: Int,
        current: [String],
        previous: [(year: Int, names: [String])],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(result.currentSeasonYear, season, file: file, line: line)
        XCTAssertEqual(result.current.map(\.name), current, file: file, line: line)
        XCTAssertEqual(result.previous.map { $0.year }, previous.map { $0.year }, file: file, line: line)
        XCTAssertEqual(result.previous.map { $0.items.map(\.name) }, previous.map { $0.names }, file: file, line: line)
    }

    // MARK: - Switch-over constant

    func testSwitchOverMonthIsJuly() {
        XCTAssertEqual(CeremonyYearGrouping.switchOverMonth, 7)
    }

    // MARK: - Case 1: season year

    func testCase1_seasonYearSwitchesOnFirstOfJuly() {
        let t1 = today(2026, 6, 30)
        XCTAssertEqual(
            CeremonyYearGrouping.currentSeasonYear(today: t1.0, calendar: t1.1), 2026, "T=2026-06-30"
        )

        let t2 = today(2026, 7, 1)
        XCTAssertEqual(
            CeremonyYearGrouping.currentSeasonYear(today: t2.0, calendar: t2.1), 2027, "T=2026-07-01"
        )

        let t3 = today(2026, 12, 10)
        XCTAssertEqual(
            CeremonyYearGrouping.currentSeasonYear(today: t3.0, calendar: t3.1), 2027, "T=2026-12-10"
        )

        let t4 = today(2027, 1, 1)
        XCTAssertEqual(
            CeremonyYearGrouping.currentSeasonYear(today: t4.0, calendar: t4.1), 2027, "T=2027-01-01"
        )
    }

    // MARK: - Case 2: basic split

    func testCase2_basicSplitByOpenAndClosedYears() {
        let result = sections(
            [Sample.a, Sample.b, Sample.c, Sample.d, Sample.e, Sample.f],
            today: today(2026, 12, 10)
        )
        assertSections(
            result,
            season: 2027,
            current: ["A", "B"],
            previous: [
                (year: 2026, names: ["C", "D"]),
                (year: 2025, names: ["E"]),
                (year: 2024, names: ["F"]),
            ]
        )
    }

    // MARK: - Case 3: order

    func testCase3_inputOrderKeptInsideYearAndAcrossYears() {
        let result1 = sections([Sample.d, Sample.c], today: today(2026, 12, 10))
        assertSections(
            result1,
            season: 2027,
            current: [],
            previous: [(year: 2026, names: ["D", "C"])]
        )

        let result2 = sections([Sample.f, Sample.c, Sample.e], today: today(2026, 12, 10))
        assertSections(
            result2,
            season: 2027,
            current: [],
            previous: [
                (year: 2026, names: ["C"]),
                (year: 2025, names: ["E"]),
                (year: 2024, names: ["F"]),
            ]
        )
    }

    // MARK: - Case 4: before switch-over

    func testCase4_beforeSwitchOverThisYearIsCurrent() {
        let result = sections([Sample.c, Sample.e], today: today(2026, 6, 30))
        assertSections(
            result,
            season: 2026,
            current: ["C"],
            previous: [(year: 2025, names: ["E"])]
        )
    }

    // MARK: - Case 5: on switch-over day

    func testCase5_onSwitchOverDayLastYearMovesToPrevious() {
        let result = sections([Sample.c, Sample.e], today: today(2026, 7, 1))
        assertSections(
            result,
            season: 2027,
            current: [],
            previous: [
                (year: 2026, names: ["C"]),
                (year: 2025, names: ["E"]),
            ]
        )
    }

    // MARK: - Case 6: upcoming keeps its year open

    func testCase6_upcomingCeremonyKeepsWholeYearOpen() {
        // T=2026-08-01: X (2026-09-20) is still upcoming, so all of 2026 stays open.
        let beforeDay = sections([Sample.x, Sample.c], today: today(2026, 8, 1))
        assertSections(
            beforeDay,
            season: 2027,
            current: ["X", "C"],
            previous: []
        )

        // T=2026-09-20: same day counts as upcoming, so 2026 stays open.
        let sameDay = sections([Sample.x, Sample.c], today: today(2026, 9, 20))
        assertSections(
            sameDay,
            season: 2027,
            current: ["X", "C"],
            previous: []
        )

        // T=2026-09-21: X is no longer upcoming, so 2026 closes.
        let dayAfter = sections([Sample.x, Sample.c], today: today(2026, 9, 21))
        assertSections(
            dayAfter,
            season: 2027,
            current: [],
            previous: [(year: 2026, names: ["X", "C"])]
        )
    }

    // MARK: - Case 7: fallback year string when there is no date

    func testCase7_fallbackYear2026IsPreviousYear() {
        let it = Item(name: "it", date: nil, year: "2026")
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: [],
            previous: [(year: 2026, names: ["it"])]
        )
    }

    func testCase7_fallbackYear2027IsCurrent() {
        let it = Item(name: "it", date: nil, year: "2027")
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: ["it"],
            previous: []
        )
    }

    func testCase7_fallbackYearWithSurroundingSpacesIsTrimmed() {
        let it = Item(name: "it", date: nil, year: " 2025 ")
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: [],
            previous: [(year: 2025, names: ["it"])]
        )
    }

    func testCase7_unparseableFallbackYearIsCurrent() {
        let it = Item(name: "it", date: nil, year: "abc")
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: ["it"],
            previous: []
        )
    }

    func testCase7_emptyFallbackYearIsCurrent() {
        let it = Item(name: "it", date: nil, year: "")
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: ["it"],
            previous: []
        )
    }

    func testCase7_nilFallbackYearIsCurrent() {
        let it = Item(name: "it", date: nil, year: nil)
        assertSections(
            sections([it], today: today(2026, 12, 10)),
            season: 2027,
            current: ["it"],
            previous: []
        )
    }

    // MARK: - Case 8: device behind UTC

    func testCase8_todayInDeviceZoneButCeremonyDayReadInUTC() {
        // 2027-01-01T00:00Z is 31 Dec 2026 in New York, but its UTC year is 2027.
        let it = Item(name: "it", date: utc(2027, 1, 1), year: nil)
        let result = sections([it], today: today(2027, 8, 1, tz: "America/New_York"))
        assertSections(
            result,
            season: 2028,
            current: [],
            previous: [(year: 2027, names: ["it"])]
        )
    }

    // MARK: - Case 9: empty input

    func testCase9_emptyInputGivesEmptySections() {
        let result = sections([], today: today(2026, 12, 10))
        assertSections(
            result,
            season: 2027,
            current: [],
            previous: []
        )
    }

    // MARK: - Case 10: only past years

    func testCase10_onlyPastYearsAreAllPrevious() {
        let result = sections([Sample.c, Sample.d], today: today(2026, 12, 10))
        assertSections(
            result,
            season: 2027,
            current: [],
            previous: [(year: 2026, names: ["C", "D"])]
        )
    }

    // MARK: - Case 11: a later year beyond the season

    func testCase11_laterYearBeyondSeasonIsCurrent() {
        let it = Item(name: "it", date: utc(2028, 2, 1), year: nil)
        let result = sections([it], today: today(2026, 12, 10))
        assertSections(
            result,
            season: 2027,
            current: ["it"],
            previous: []
        )
    }

    // MARK: - Device calendar and time zone

    func testBuddhistDeviceCalendarStillUsesGregorianYears() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "Australia/Sydney")!
        let date = today(2026, 12, 10).0
        XCTAssertEqual(CeremonyYearGrouping.currentSeasonYear(today: date, calendar: buddhist), 2027)
        assertSections(
            sections([Sample.a, Sample.c], today: (date, buddhist)),
            season: 2027,
            current: ["A"],
            previous: [(year: 2026, names: ["C"])]
        )
    }

    func testJapaneseDeviceCalendarStillUsesGregorianYears() {
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = TimeZone(identifier: "Australia/Sydney")!
        let date = today(2026, 12, 10).0
        XCTAssertEqual(CeremonyYearGrouping.currentSeasonYear(today: date, calendar: japanese), 2027)
        assertSections(
            sections([Sample.a, Sample.c], today: (date, japanese)),
            season: 2027,
            current: ["A"],
            previous: [(year: 2026, names: ["C"])]
        )
    }

    func testTodayIsReadInDeviceTimeZoneNotUTC() {
        // 08:00 on 1 July in Sydney is still 30 June in UTC; the season must already be 2027.
        let sydney = calendar("Australia/Sydney")
        let date = sydney.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 8, minute: 0, second: 0))!
        XCTAssertEqual(CeremonyYearGrouping.currentSeasonYear(today: date, calendar: sydney), 2027)
        assertSections(
            sections([Sample.c, Sample.e], today: (date, sydney)),
            season: 2027,
            current: [],
            previous: [(year: 2026, names: ["C"]), (year: 2025, names: ["E"])]
        )
    }

    func testCeremonyDayIsReadInUTCWhateverTheDeviceTimeZone() {
        // X is 2026-09-20 00:00 UTC, which is the evening of 19 Sept in New York. Read in UTC it is today, so 2026 stays open.
        let originalZone = NSTimeZone.default
        NSTimeZone.default = TimeZone(identifier: "America/New_York")!
        defer { NSTimeZone.default = originalZone }
        let result = sections([Sample.x, Sample.c], today: today(2026, 9, 20, tz: "America/New_York"))
        assertSections(result, season: 2027, current: ["X", "C"], previous: [])
    }
}
