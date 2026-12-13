import Foundation

/// Which award a competition belongs to: its event type and ceremony year.
nonisolated struct AwardKey: Hashable {
    /// The event type ID (canonical). Nil for old competitions with no event.
    let event: String?
    /// The ceremony year, e.g. "2027", trimmed of whitespace.
    let year: String

    init(event: String?, year: String) {
        self.event = event
        self.year = year.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The ceremony facts the Competitions screen needs, built from `Ceremony`.
nonisolated struct AwardCeremony: Equatable {
    let id: String
    /// Canonical event type ID, used only to match competitions.
    let event: String?
    /// The ceremony's own `event` value, unchanged. Use it for Firestore queries.
    let queryEvent: String?
    /// The ceremony's own `year` value, unchanged.
    let year: String
    let date: Date?
    let isHidden: Bool
    let isComplete: Bool
}

/// The award chips' selection.
nonisolated enum AwardFilter: Hashable {
    case all
    case event(String?)
}

/// One award chip: "All 6", "Oscars 4".
nonisolated struct AwardChip: Equatable {
    let filter: AwardFilter
    let title: String
    let count: Int

    /// "Oscars, 4 competitions".
    var accessibilityLabel: String { "\(title), \(CompetitionAwardGrouping.competitionCountText(count))" }
}

/// One award card: its competitions and, when found, its ceremony.
nonisolated struct AwardGroup<Item> {
    let key: AwardKey
    /// The event type's display name, e.g. "Oscars".
    let name: String
    let ceremony: AwardCeremony?
    let items: [Item]

    /// "Oscars 2027", or just the name when the year is empty.
    var title: String { key.year.isEmpty ? name : "\(name) \(key.year)" }
}

/// What an award card's header links to.
nonisolated enum AwardLink: Equatable {
    case none
    case picks
    case results
}

/// Groups the Competitions screen by award. All rules: comp-award-spec.md.
nonisolated enum CompetitionAwardGrouping {
    static let unknownEventName = "Unknown Event"
    static let allChipTitle = "All"
    static let resultsText = "Results"
    static let emptySeasonMessage = "Create a competition or join one with an invite code."

    /// Award chips for `items`: "All" first, then one chip per event, sorted by title. Empty when fewer than two events.
    static func chips<Item>(for items: [Item], event: (Item) -> String?, name: (String?) -> String) -> [AwardChip] {
        var counts: [String?: Int] = [:]
        for item in items {
            counts[event(item), default: 0] += 1
        }
        guard counts.count >= 2 else { return [] }

        let rows: [(id: String?, count: Int, title: String)] = counts.map { entry in
            (id: entry.key, count: entry.value, title: name(entry.key))
        }
        let sortedRows = rows.sorted { a, b in
            let order = a.title.caseInsensitiveCompare(b.title)
            if order != .orderedSame { return order == .orderedAscending }
            // Same title: event id ascending, nil first.
            guard let aId = a.id else { return b.id != nil }
            guard let bId = b.id else { return false }
            return aId < bId
        }
        let eventChips = sortedRows.map { row in
            AwardChip(filter: .event(row.id), title: row.title, count: row.count)
        }
        return [AwardChip(filter: .all, title: allChipTitle, count: items.count)] + eventChips
    }

    /// `selected` when one of `chips` has it, otherwise `.all`.
    static func effectiveFilter(_ selected: AwardFilter, chips: [AwardChip]) -> AwardFilter {
        if selected == .all { return .all }
        if chips.contains(where: { $0.filter == selected }) { return selected }
        return .all
    }

    /// The items that pass `filter`, in input order.
    static func filter<Item>(_ items: [Item], by filter: AwardFilter, event: (Item) -> String?) -> [Item] {
        switch filter {
        case .all:
            return items
        case .event(let eventId):
            return items.filter { event($0) == eventId }
        }
    }

    /// The ceremony for an award: not hidden, same event, same trimmed year; the latest date wins.
    static func ceremony(for key: AwardKey, in ceremonies: [AwardCeremony]) -> AwardCeremony? {
        guard let keyEvent = key.event else { return nil }
        var best: AwardCeremony?
        for candidate in ceremonies {
            guard !candidate.isHidden,
                  candidate.event == keyEvent,
                  candidate.year.trimmingCharacters(in: .whitespacesAndNewlines) == key.year
            else { continue }
            guard let current = best else {
                best = candidate
                continue
            }
            if let newDate = candidate.date {
                if let currentDate = current.date {
                    if newDate > currentDate { best = candidate }
                } else {
                    best = candidate
                }
            }
        }
        return best
    }

    /// Award cards for `items` (already filtered and sorted), in display order.
    static func groups<Item>(for items: [Item], ceremonies: [AwardCeremony], today: Date, calendar: Calendar = .current,
                             key: (Item) -> AwardKey, name: (String?) -> String) -> [AwardGroup<Item>] {
        // Bucket by award, keeping first-seen key order and input order inside each bucket.
        var awardKeys: [AwardKey] = []
        var buckets: [AwardKey: [Item]] = [:]
        for item in items {
            let awardKey = key(item)
            if buckets[awardKey] == nil {
                awardKeys.append(awardKey)
            }
            buckets[awardKey, default: []].append(item)
        }

        let unsorted: [AwardGroup<Item>] = awardKeys.map { awardKey in
            AwardGroup<Item>(
                key: awardKey,
                name: name(awardKey.event),
                ceremony: CompetitionAwardGrouping.ceremony(for: awardKey, in: ceremonies),
                items: buckets[awardKey] ?? []
            )
        }

        // Rank 0: upcoming or today (date ascending). Rank 1: no date. Rank 2: date passed (date descending).
        func rank(_ group: AwardGroup<Item>) -> Int {
            guard let date = group.ceremony?.date else { return 1 }
            return CompetitionAwardGrouping.daysUntil(date, today: today, calendar: calendar) >= 0 ? 0 : 2
        }

        func precedes(_ a: AwardGroup<Item>, _ b: AwardGroup<Item>) -> Bool {
            let rankA = rank(a)
            let rankB = rank(b)
            if rankA != rankB { return rankA < rankB }

            if rankA == 0, let dateA = a.ceremony?.date, let dateB = b.ceremony?.date, dateA != dateB {
                return dateA < dateB
            }
            if rankA == 2, let dateA = a.ceremony?.date, let dateB = b.ceremony?.date, dateA != dateB {
                return dateA > dateB
            }

            // Name case-insensitive A–Z.
            let nameOrder = a.name.caseInsensitiveCompare(b.name)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }

            // Year descending, numeric (unparsable = 0).
            let yearA = Int(a.key.year) ?? 0
            let yearB = Int(b.key.year) ?? 0
            if yearA != yearB { return yearA > yearB }

            // Event id ascending, nil first.
            guard let eventA = a.key.event else { return b.key.event != nil }
            guard let eventB = b.key.event else { return false }
            return eventA < eventB
        }

        return unsorted.sorted(by: precedes)
    }

    /// This season's award cards, and earlier years grouped.
    static func sections<Item>(for groups: [AwardGroup<Item>], today: Date, calendar: Calendar = .current) -> CeremonyYearSections<AwardGroup<Item>> {
        CeremonyYearGrouping.sections(
            for: groups,
            today: today,
            calendar: calendar,
            date: { $0.ceremony?.date },
            fallbackYear: { $0.key.year }
        )
    }

    /// Days from today (device zone) to the ceremony's day (read in UTC). Negative when it has passed.
    static func daysUntil(_ date: Date, today: Date, calendar: Calendar = .current) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone

        let ceremonyParts = utc.dateComponents([.year, .month, .day], from: date)
        let todayParts = local.dateComponents([.year, .month, .day], from: today)
        guard let ceremonyDay = utc.date(from: ceremonyParts),
              let todayDay = utc.date(from: todayParts)
        else { return 0 }
        return utc.dateComponents([.day], from: todayDay, to: ceremonyDay).day ?? 0
    }

    /// "Today", "Tomorrow", "in 5 days", "in 3 weeks", "in 3 months"; nil when it has passed.
    static func countdownText(daysUntil days: Int) -> String? {
        switch days {
        case ..<0:
            return nil
        case 0:
            return "Today"
        case 1:
            return "Tomorrow"
        case 2...13:
            return "in \(days) days"
        case 14...62:
            return "in \(days / 7) weeks"
        default:
            return "in \(days / 30) months"
        }
    }

    /// "Sun 14 Mar": the ceremony's day, read in UTC.
    static func dateText(_ date: Date, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }

    /// "Sun 10 Jan · in 4 weeks"; just the date once it has passed; nil without a ceremony date.
    static func subtitle(for ceremony: AwardCeremony?, today: Date, calendar: Calendar = .current, locale: Locale = .current) -> String? {
        guard let ceremony, let date = ceremony.date else { return nil }
        let text = dateText(date, locale: locale)
        let days = daysUntil(date, today: today, calendar: calendar)
        if days < 0 { return text }
        if let countdown = countdownText(daysUntil: days) {
            return "\(text) · \(countdown)"
        }
        return text
    }

    /// What the award card's header links to.
    static func link(for ceremony: AwardCeremony?, allInactive: Bool, today: Date, calendar: Calendar = .current) -> AwardLink {
        guard let ceremony else { return .none }
        if allInactive { return .none }
        if ceremony.isComplete { return .results }
        if let date = ceremony.date, daysUntil(date, today: today, calendar: calendar) < 0 {
            return .results
        }
        return .picks
    }

    /// How many of `categoryIds` have a vote.
    static func pickedCount(categoryIds: [String], votedCategoryIds: Set<String>) -> Int {
        categoryIds.filter { votedCategoryIds.contains($0) }.count
    }

    /// "Picks 9/27", or "Picks" while the numbers are unknown or there are no categories.
    static func picksText(picked: Int?, total: Int?) -> String {
        if let picked, let total, total > 0 {
            return "Picks \(picked)/\(total)"
        }
        return "Picks"
    }

    /// VoiceOver label for the header link.
    static func linkAccessibilityLabel(_ link: AwardLink, picked: Int?, total: Int?, awardTitle: String) -> String {
        switch link {
        case .none:
            return ""
        case .results:
            return "Results for \(awardTitle). Opens the ceremony."
        case .picks:
            if let picked, let total, total > 0 {
                return "Your picks for \(awardTitle): \(picked) of \(total). Opens the ceremony."
            }
            return "Your picks for \(awardTitle). Opens the ceremony."
        }
    }

    /// "1 competition", "5 competitions".
    static func competitionCountText(_ count: Int) -> String {
        if count == 1 { return "1 competition" }
        return "\(count) competitions"
    }

    /// "12 players · Yours", "1 player · Joined".
    static func rowDetail(participantCount: Int, isOwner: Bool) -> String {
        let players = participantCount == 1 ? "1 player" : "\(participantCount) players"
        let owner = isOwner ? "Yours" : "Joined"
        return "\(players) · \(owner)"
    }

    /// "Code K7QW2P".
    static func inviteCodeText(_ code: String) -> String {
        "Code \(code)"
    }

    /// "Invite code K7QW2P. Opens copy and share."
    static func inviteCodeAccessibilityLabel(_ code: String) -> String {
        "Invite code \(code). Opens copy and share."
    }

    /// "Nothing for 2027 yet", or "No Oscars competitions for 2027 yet" when an award is selected.
    static func emptySeasonTitle(year: Int, filterName: String?) -> String {
        if let filterName {
            return "No \(filterName) competitions for \(String(year)) yet"
        }
        return "Nothing for \(String(year)) yet"
    }
}
