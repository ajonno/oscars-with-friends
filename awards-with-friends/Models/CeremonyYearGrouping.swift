import Foundation

/// One earlier year on the Ceremonies screen, shown as a single collapsible row.
nonisolated struct CeremonyYearGroup<Item> {
    let year: Int
    let items: [Item]
}

/// The Ceremonies list split for display: this season listed one by one, earlier years grouped.
nonisolated struct CeremonyYearSections<Item> {
    /// The year whose ceremonies count as "this season".
    let currentSeasonYear: Int
    /// Ceremonies in open years (see rules), in input order.
    let current: [Item]
    /// Closed years, newest first; input order kept inside each year.
    let previous: [CeremonyYearGroup<Item>]
}

/// Groups ceremonies by the year they are held for the Ceremonies screen.
nonisolated enum CeremonyYearGrouping {
    /// Month (1–12) on whose first day next year's ceremonies become "this season".
    static let switchOverMonth = 7

    /// Gregorian calendar fixed to UTC, used to read ceremony dates.
    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    /// Today's year before 1 July, next year from 1 July. `today` is read in `calendar`'s time zone,
    /// always on the Gregorian calendar (a phone set to the Buddhist or Japanese calendar still gets 2027).
    static func currentSeasonYear(today: Date, calendar: Calendar = .current) -> Int {
        let parts = gregorian(in: calendar).dateComponents([.year, .month], from: today)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        return month >= switchOverMonth ? year + 1 : year
    }

    /// Splits `items` (already filtered and sorted) into this season and earlier years.
    /// - `date`: the ceremony date, read in UTC to get its calendar day and year.
    /// - `fallbackYear`: the ceremony's `year` string, used only when `date` is nil.
    static func sections<Item>(
        for items: [Item],
        today: Date,
        calendar: Calendar = .current,
        date: (Item) -> Date?,
        fallbackYear: (Item) -> String?
    ) -> CeremonyYearSections<Item> {
        let seasonYear = currentSeasonYear(today: today, calendar: calendar)
        let todayKey = dayKey(gregorian(in: calendar).dateComponents([.year, .month, .day], from: today))

        // Pass 1: the group year of each item, and the years that hold an upcoming ceremony.
        var groupYears: [Int?] = []
        groupYears.reserveCapacity(items.count)
        var yearsWithUpcoming = Set<Int>()
        for item in items {
            if let ceremonyDate = date(item) {
                let parts = utcCalendar.dateComponents([.year, .month, .day], from: ceremonyDate)
                let isUpcoming = dayKey(parts) >= todayKey
                if isUpcoming, let year = parts.year {
                    yearsWithUpcoming.insert(year)
                }
                groupYears.append(parts.year)
            } else {
                groupYears.append(wholeYear(from: fallbackYear(item)))
            }
        }

        // Pass 2: build the current list and the closed-year buckets, both in input order.
        var current: [Item] = []
        var buckets: [Int: [Item]] = [:]
        for (item, groupYear) in zip(items, groupYears) {
            guard let year = groupYear else {
                current.append(item)
                continue
            }
            if year >= seasonYear || yearsWithUpcoming.contains(year) {
                current.append(item)
            } else {
                buckets[year, default: []].append(item)
            }
        }

        // Closed years, newest first.
        let previous: [CeremonyYearGroup<Item>] = buckets
            .sorted { $0.key > $1.key }
            .map { CeremonyYearGroup(year: $0.key, items: $0.value) }

        return CeremonyYearSections(
            currentSeasonYear: seasonYear,
            current: current,
            previous: previous
        )
    }

    /// A Gregorian calendar in `calendar`'s time zone, so years match the ceremony dates whatever
    /// calendar the device is set to.
    private static func gregorian(in calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    /// Calendar day as an integer, year * 10_000 + month * 100 + day, for ordering days.
    private static func dayKey(_ parts: DateComponents) -> Int {
        (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// The whole number in a `year` string, ignoring surrounding whitespace; nil when it is not one.
    private static func wholeYear(from text: String?) -> Int? {
        text.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}
