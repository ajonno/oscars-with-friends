import Foundation

/// The status of one category for the user, which decides its pill, tone and glyph.
nonisolated enum CategoryListStatus: Equatable, CaseIterable {
    case toPick
    case picked
    case lockedPicked
    case lockedNoPick
    case correct
    case incorrect
    case decided
    case open
    case locked
}

/// The colour family of a status pill.
nonisolated enum CategoryStatusTone: Equatable, CaseIterable {
    case blue
    case green
    case orange
    case gold
    case red
    case grey
}

/// The icon shown in a status pill.
nonisolated enum CategoryStatusGlyph: Equatable {
    case plus
    case check
    case lock
    case trophy
    case xmark
    case dash

    /// The SF Symbols name for this glyph.
    var systemImageName: String {
        switch self {
        case .plus: return "plus"
        case .check: return "checkmark"
        case .lock: return "lock.fill"
        case .trophy: return "trophy.fill"
        case .xmark: return "xmark"
        case .dash: return "minus"
        }
    }
}

/// A filter chip on the category list.
nonisolated enum CategoryListFilter: String, CaseIterable, Equatable {
    case all
    case toPick
    case picked
    case locked
    case results

    /// The chip label.
    var label: String {
        switch self {
        case .all: return "All"
        case .toPick: return "To pick"
        case .picked: return "Picked"
        case .locked: return "Locked"
        case .results: return "Results"
        }
    }
}

/// One category as the list screen needs it.
nonisolated struct CategoryListItem: Equatable, Identifiable {
    let id: String
    let name: String
    let nominees: [Nominee]
    let isLocked: Bool
    let correctNomineeIds: [String]
    let votedNomineeId: String?
}

/// Whether the user is in a competition and whether they can vote.
nonisolated struct CategoryListContext: Equatable {
    let inCompetition: Bool
    let canVote: Bool
}

/// The letter and colour index shown on a poster that has no image.
nonisolated struct CategoryPosterLetter: Equatable {
    let letter: String
    let colorIndex: Int
}

/// What the poster thumbnail on a category row shows.
nonisolated enum CategoryPosterContent: Equatable {
    case image(URL)
    case letter(CategoryPosterLetter)
    case empty
}

/// Display state for one category row: a card with a status pill, title, line, detail and poster.
nonisolated struct CategoryRowState: Equatable, Identifiable {
    let id: String
    let title: String
    let status: CategoryListStatus
    let pillLabel: String
    let tone: CategoryStatusTone
    let glyph: CategoryStatusGlyph
    let line: String
    let detail: String?
    let poster: CategoryPosterContent
    let accessibilityLabel: String

    /// Builds the row state for a category in the given context.
    init(item: CategoryListItem, context: CategoryListContext) {
        let resolvedStatus = CategoryListLogic.status(for: item, context: context)
        let pickId = context.inCompetition ? item.votedNomineeId : nil
        let picked = pickId.flatMap { id in item.nominees.first(where: { $0.id == id }) }
        let winners = CategoryListLogic.winners(of: item)

        let rowLine: String
        switch resolvedStatus {
        case .picked, .lockedPicked:
            if let picked {
                rowLine = "Your pick: \(picked.title)"
            } else {
                rowLine = "Pick made"
            }
        case .correct, .incorrect, .decided:
            rowLine = CategoryListLogic.winnerText(winners)
        case .lockedNoPick:
            rowLine = "No pick made"
        case .toPick, .open, .locked:
            rowLine = CategoryListLogic.nomineeCountText(item.nominees.count)
        }

        let rowDetail: String?
        switch resolvedStatus {
        case .picked, .lockedPicked, .correct:
            rowDetail = CategoryListLogic.subtitle(of: picked)
        case .incorrect:
            rowDetail = picked.map { "Your pick: \($0.title)" }
        case .decided:
            rowDetail = winners.count == 1 ? CategoryListLogic.subtitle(of: winners.first) : nil
        case .toPick, .lockedNoPick, .open, .locked:
            rowDetail = nil
        }

        let posterNominee: Nominee?
        switch resolvedStatus {
        case .picked, .lockedPicked, .correct, .incorrect:
            posterNominee = picked ?? winners.first
        case .decided:
            posterNominee = winners.first
        case .toPick, .lockedNoPick, .open, .locked:
            posterNominee = nil
        }

        let posterContent: CategoryPosterContent
        if let nominee = posterNominee {
            if let url = CategoryListLogic.imageURL(for: nominee) {
                posterContent = .image(url)
            } else {
                posterContent = .letter(CategoryListLogic.posterLetter(for: nominee))
            }
        } else {
            posterContent = .empty
        }

        let pillText = CategoryListLogic.pillLabel(for: resolvedStatus)
        let rowTone = CategoryListLogic.tone(for: resolvedStatus)
        let rowGlyph = CategoryListLogic.glyph(for: resolvedStatus)

        var label = "\(item.name), \(pillText), \(rowLine)"
        if let rowDetail {
            label += ", \(rowDetail)"
        }

        self.id = item.id
        self.title = item.name
        self.status = resolvedStatus
        self.pillLabel = pillText
        self.tone = rowTone
        self.glyph = rowGlyph
        self.line = rowLine
        self.detail = rowDetail
        self.poster = posterContent
        self.accessibilityLabel = label
    }
}

/// Counts for the progress summary at the top of the category list.
nonisolated struct CategoryListSummary: Equatable {
    let pickedCount: Int
    let total: Int
    let decidedWithPick: Int
    let correctCount: Int

    /// Counts the picks, decided categories and correct picks across the given categories.
    init(items: [CategoryListItem], context: CategoryListContext) {
        let statuses = items.map { CategoryListLogic.status(for: $0, context: context) }
        let pickStatuses: Set<CategoryListStatus> = [.picked, .lockedPicked, .correct, .incorrect]
        self.pickedCount = statuses.filter { pickStatuses.contains($0) }.count
        self.total = items.count
        self.decidedWithPick = statuses.filter { $0 == .correct || $0 == .incorrect }.count
        self.correctCount = statuses.filter { $0 == .correct }.count
    }

    /// The share of categories that have a pick, from 0 to 1.
    var fraction: Double {
        total == 0 ? 0 : Double(pickedCount) / Double(total)
    }

    /// The picked count as text, such as "2 of 5 picked".
    var pickedText: String {
        "\(pickedCount) of \(total) picked"
    }

    /// The correct count as text, or nil when no decided category has a pick.
    var correctText: String? {
        decidedWithPick > 0 ? "\(correctCount) of \(decidedWithPick) correct" : nil
    }
}

/// A foreground or background colour as 0xRRGGBB values for light and dark appearance.
nonisolated struct CategoryColorPair: Equatable {
    let light: UInt32
    let dark: UInt32
}

/// The colours for the category list, with light and dark values for each.
nonisolated enum CategoryListPalette {
    /// The page background.
    static let page = CategoryColorPair(light: 0xF2F2F7, dark: 0x000000)
    /// The card background.
    static let card = CategoryColorPair(light: 0xFFFFFF, dark: 0x1C1C1E)
    /// The main text colour.
    static let primaryText = CategoryColorPair(light: 0x000000, dark: 0xFFFFFF)
    /// The secondary text colour.
    static let secondaryText = CategoryColorPair(light: 0x55555A, dark: 0xAEAEB2)
    /// The accent colour.
    static let accent = CategoryColorPair(light: 0x0A63D1, dark: 0x4DA3FF)
    /// The colour for content drawn on the accent colour.
    static let onAccent = CategoryColorPair(light: 0xFFFFFF, dark: 0x000000)
    /// The track colour behind the progress bar.
    static let track = CategoryColorPair(light: 0xE5E5EA, dark: 0x38383A)
    /// The alpha used to tint a status in light appearance.
    static let tintAlphaLight: Double = 0.10
    /// The alpha used to tint a status in dark appearance.
    static let tintAlphaDark: Double = 0.16
    /// The background colours for letter posters, indexed by the poster letter's colour index.
    static let posterTiles: [UInt32] = [0x3D3B8E, 0x7A2E3B, 0x2F5D50, 0x8A5A1F, 0x3E4A61, 0x5B2C6F, 0x1F4E79, 0x6B3E26]

    /// The colour pair for a status tone.
    static func tone(_ tone: CategoryStatusTone) -> CategoryColorPair {
        switch tone {
        case .blue: return CategoryColorPair(light: 0x0A63D1, dark: 0x4DA3FF)
        case .green: return CategoryColorPair(light: 0x1B7A36, dark: 0x30D158)
        case .orange: return CategoryColorPair(light: 0xA35200, dark: 0xFF9F0A)
        case .gold: return CategoryColorPair(light: 0x7A5F00, dark: 0xFFD60A)
        case .red: return CategoryColorPair(light: 0xC0262D, dark: 0xFF6961)
        case .grey: return CategoryColorPair(light: 0x5E5E63, dark: 0xAEAEB2)
        }
    }

    /// The WCAG 2 relative luminance of a 0xRRGGBB colour, from 0 (black) to 1 (white).
    static func relativeLuminance(_ rgb: UInt32) -> Double {
        func linear(_ channel: UInt32) -> Double {
            let c = Double(channel) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let r = linear((rgb >> 16) & 0xFF)
        let g = linear((rgb >> 8) & 0xFF)
        let b = linear(rgb & 0xFF)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// The WCAG 2 contrast ratio between two 0xRRGGBB colours, from 1 to 21.
    static func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// The colour made by drawing a foreground colour at the given alpha over a background colour.
    static func blend(_ foreground: UInt32, alpha: Double, over background: UInt32) -> UInt32 {
        func mix(_ shift: UInt32) -> UInt32 {
            let f = Double((foreground >> shift) & 0xFF)
            let b = Double((background >> shift) & 0xFF)
            let value = Int((f * alpha + b * (1 - alpha)).rounded())
            return UInt32(value)
        }
        return (mix(16) << 16) | (mix(8) << 8) | mix(0)
    }
}

/// The rules for the category list: status, filters, search, row text and empty states.
nonisolated enum CategoryListLogic {
    private static let pickStatuses: Set<CategoryListStatus> = [.picked, .lockedPicked, .correct, .incorrect]

    /// The status of a category for the user, from its results, the competition and voting state.
    static func status(for item: CategoryListItem, context: CategoryListContext) -> CategoryListStatus {
        let pick = context.inCompetition ? item.votedNomineeId : nil
        if !item.correctNomineeIds.isEmpty {
            guard let votedId = pick else { return .decided }
            return item.correctNomineeIds.contains(votedId) ? .correct : .incorrect
        }
        if !context.inCompetition {
            return item.isLocked ? .locked : .open
        }
        if item.isLocked || !context.canVote {
            return pick == nil ? .lockedNoPick : .lockedPicked
        }
        return pick == nil ? .toPick : .picked
    }

    /// The text shown in the status pill for a status.
    static func pillLabel(for status: CategoryListStatus) -> String {
        switch status {
        case .toPick: return "To pick"
        case .picked: return "Picked"
        case .lockedPicked: return "Locked"
        case .lockedNoPick: return "Locked"
        case .correct: return "Correct"
        case .incorrect: return "Incorrect"
        case .decided: return "Decided"
        case .open: return "Open"
        case .locked: return "Locked"
        }
    }

    /// The colour family of the status pill for a status.
    static func tone(for status: CategoryListStatus) -> CategoryStatusTone {
        switch status {
        case .toPick: return .blue
        case .picked: return .green
        case .lockedPicked: return .orange
        case .lockedNoPick: return .orange
        case .correct: return .gold
        case .incorrect: return .red
        case .decided: return .grey
        case .open: return .grey
        case .locked: return .grey
        }
    }

    /// The icon shown in the status pill for a status.
    static func glyph(for status: CategoryListStatus) -> CategoryStatusGlyph {
        switch status {
        case .toPick: return .plus
        case .picked: return .check
        case .lockedPicked: return .lock
        case .lockedNoPick: return .lock
        case .correct: return .trophy
        case .incorrect: return .xmark
        case .decided: return .trophy
        case .open: return .dash
        case .locked: return .lock
        }
    }

    /// The nominee count as text, such as "1 nominee" or "5 nominees".
    static func nomineeCountText(_ count: Int) -> String {
        count == 1 ? "1 nominee" : "\(count) nominees"
    }

    /// The nominees that won a category, in the order of its correct nominee ids.
    static func winners(of item: CategoryListItem) -> [Nominee] {
        item.correctNomineeIds.compactMap { nomineeId in
            item.nominees.first(where: { $0.id == nomineeId })
        }
    }

    /// The winner line for a category, such as "Winner: Anora" or "Winners: A, B".
    static func winnerText(_ winners: [Nominee]) -> String {
        guard let first = winners.first else { return "Winner announced" }
        if winners.count == 1 {
            return "Winner: \(first.title)"
        }
        return "Winners: " + winners.map { $0.title }.joined(separator: ", ")
    }

    /// The trimmed subtitle of a nominee, or nil when there is none or it is blank.
    static func subtitle(of nominee: Nominee?) -> String? {
        guard let text = nominee?.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        return text
    }

    /// The http or https image URL of a nominee, or nil when the image text is blank, unparseable or another scheme.
    static func imageURL(for nominee: Nominee) -> URL? {
        let text = nominee.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        return scheme == "http" || scheme == "https" ? url : nil
    }

    /// The letter and colour index for a nominee's letter poster, taken from its subtitle (the film) or title.
    static func posterLetter(for nominee: Nominee) -> CategoryPosterLetter {
        let raw = subtitle(of: nominee) ?? nominee.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes = CharacterSet(charactersIn: "\"\u{201C}\u{201D}")
        let quoteCharacters: Set<Character> = ["\"", "\u{201C}", "\u{201D}"]
        let film = raw.trimmingCharacters(in: quotes).trimmingCharacters(in: .whitespacesAndNewlines)

        var checksum = 0
        for unit in film.utf16 {
            checksum = (checksum * 31 + Int(unit)) % 9973
        }

        var rest = film
        if rest.hasPrefix("The ") {
            rest = String(rest.dropFirst(4))
        } else if rest.hasPrefix("A ") {
            rest = String(rest.dropFirst(2))
        }
        while let first = rest.first, quoteCharacters.contains(first) {
            rest.removeFirst()
        }
        let letter = rest.first.map { String($0).uppercased() } ?? "?"
        return CategoryPosterLetter(letter: letter, colorIndex: checksum % 8)
    }

    /// Whether a category belongs under a filter chip for its status.
    static func matches(_ filter: CategoryListFilter, item: CategoryListItem, context: CategoryListContext) -> Bool {
        let itemStatus = status(for: item, context: context)
        switch filter {
        case .all:
            return true
        case .toPick:
            return itemStatus == .toPick
        case .picked:
            return pickStatuses.contains(itemStatus)
        case .locked:
            return itemStatus == .lockedPicked || itemStatus == .lockedNoPick || itemStatus == .locked
        case .results:
            return itemStatus == .correct || itemStatus == .incorrect || itemStatus == .decided
        }
    }

    /// The number of categories that match a filter and the search query, so a chip's count
    /// equals the rows it shows. An empty query counts every category under the filter.
    static func count(_ filter: CategoryListFilter, items: [CategoryListItem], query: String = "", context: CategoryListContext) -> Int {
        items.filter { matches(filter, item: $0, context: context) && matchesSearch(query, item: $0) }.count
    }

    /// The filter chips to show, in their fixed order, keeping the all and selected chips and those with categories.
    static func visibleFilters(items: [CategoryListItem], selected: CategoryListFilter, context: CategoryListContext) -> [CategoryListFilter] {
        var result: [CategoryListFilter] = []
        for filter in CategoryListFilter.allCases {
            if filter == .all || filter == selected {
                result.append(filter)
                continue
            }
            let matchCount = count(filter, items: items, context: context)
            switch filter {
            case .toPick, .picked:
                if context.inCompetition && matchCount > 0 {
                    result.append(filter)
                }
            case .locked, .results:
                if matchCount > 0 {
                    result.append(filter)
                }
            case .all:
                result.append(filter)
            }
        }
        return result
    }

    /// Lowercases text and removes diacritics and surrounding whitespace, for matching.
    static func normalize(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: nil)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether a category matches a search query by its name, or by a nominee's title or subtitle. An empty query matches everything.
    static func matchesSearch(_ query: String, item: CategoryListItem) -> Bool {
        let q = normalize(query)
        if q.isEmpty {
            return true
        }
        if normalize(item.name).contains(q) {
            return true
        }
        return item.nominees.contains { nominee in
            normalize(nominee.title).contains(q) || normalize(nominee.subtitle ?? "").contains(q)
        }
    }

    /// The categories that match both the filter and the search query, in their original order.
    static func visibleItems(_ items: [CategoryListItem], filter: CategoryListFilter, query: String, context: CategoryListContext) -> [CategoryListItem] {
        items.filter { item in
            matches(filter, item: item, context: context) && matchesSearch(query, item: item)
        }
    }

    /// The title shown when no categories are visible.
    static func emptyTitle(query: String, filter: CategoryListFilter) -> String {
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "No matches"
        }
        if filter == .toPick {
            return "All picked"
        }
        return "Nothing here yet"
    }

    /// The message shown when no categories are visible.
    static func emptyMessage(query: String, filter: CategoryListFilter) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let scope = filter != .all ? " in \(filter.label)." : "."
            return "No category or nominee matches \u{201C}\(trimmed)\u{201D}" + scope
        }
        if filter == .toPick {
            return "You have a pick in every open category."
        }
        return "No categories in \(filter.label) yet."
    }

    /// The link text for the user's competitions, given how many are open for voting.
    static func competitionLinkText(openCompetitionCount: Int) -> String {
        if openCompetitionCount <= 0 {
            return "View your competitions"
        }
        if openCompetitionCount == 1 {
            return "Voting in 1 competition"
        }
        return "Voting in \(openCompetitionCount) competitions"
    }

    /// The subtitle under the screen title: the picked count in a competition, otherwise the category count.
    static func headerSubtitle(items: [CategoryListItem], context: CategoryListContext) -> String {
        if context.inCompetition {
            return CategoryListSummary(items: items, context: context).pickedText
        }
        return items.count == 1 ? "1 category" : "\(items.count) categories"
    }
}
