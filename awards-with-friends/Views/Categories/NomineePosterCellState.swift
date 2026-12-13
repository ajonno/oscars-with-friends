import Foundation

/// Which border the nominee photo gets in the poster grid.
nonisolated enum NomineePosterBorder: Equatable {
    case none
    case selected
    case winner
}

/// What tapping the whole nominee card does.
nonisolated enum NomineePosterTapAction: Equatable {
    /// Picks the nominee (voting open).
    case select
    /// Plays the trailer (can't pick, nominee has a trailer).
    case playTrailer
    /// Nothing (can't pick, no trailer).
    case none
}

/// Display state for one nominee cell in the poster grid.
/// Pure value type with no SwiftUI so it can be unit tested.
nonisolated struct NomineePosterCellState: Equatable {
    /// The nominee title, exactly as given.
    let title: String
    /// The trimmed subtitle, or nil when there is none.
    let subtitle: String?
    /// The http or https image URL to load (small TMDB sizes upgraded), or nil when no usable image is given.
    let imageURL: URL?
    /// Whether this nominee is drawn as the user's pick. The caller decides which pick to draw
    /// (`NomineePick.displayed`), so a locked category still shows the submitted pick.
    let isSelected: Bool
    /// Whether this nominee won the category.
    let isWinner: Bool
    /// Whether voting is locked for the category.
    let isLocked: Bool
    /// Whether the nominee has a trailer that can be played.
    let hasTrailer: Bool
    /// Whether this nominee is the pick already submitted for the category.
    let isSavedPick: Bool
    /// Whether the grid draws some nominee as the pick (`NomineePick.showsPick`). The other tiles fade then.
    let gridShowsPick: Bool

    init(nominee: Nominee, isSelected: Bool, isWinner: Bool, isLocked: Bool, isSavedPick: Bool = false, gridShowsPick: Bool = false) {
        self.isSavedPick = isSavedPick
        self.gridShowsPick = gridShowsPick
        let subtitleText = nominee.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.subtitle = subtitleText.isEmpty ? nil : subtitleText

        let imageText = nominee.imageUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedURL: URL? = nil
        if !imageText.isEmpty, let url = URL(string: imageText), let scheme = url.scheme?.lowercased() {
            if scheme == "http" || scheme == "https" {
                resolvedURL = NomineeImageURL.displayURL(for: url)
            }
        }
        self.imageURL = resolvedURL

        self.title = nominee.title
        self.isSelected = isSelected
        self.isWinner = isWinner
        self.isLocked = isLocked

        let trailerText = nominee.trailerYouTubeId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.hasTrailer = !trailerText.isEmpty
    }

    /// True when the nominee can be picked, which is false once voting is locked.
    var isSelectable: Bool {
        return !isLocked
    }

    /// True when the selection mark should show. Shown while locked too: the caller passes only
    /// the submitted pick then, and no pick once a winner is announced (`NomineePick.displayed`).
    var showsSelection: Bool {
        return isSelected
    }

    /// True when the winner mark should show, whether or not voting is locked.
    var showsWinner: Bool {
        return isWinner
    }

    /// True when the play button should show, whether or not voting is locked.
    var showsPlayButton: Bool {
        return hasTrailer
    }

    /// The border for the photo, where a winner takes precedence over a selection.
    var border: NomineePosterBorder {
        if showsWinner {
            return .winner
        }
        if showsSelection {
            return .selected
        }
        return .none
    }

    /// True when the pick is drawn as a green card around the whole tile: picked, and not the winner.
    var showsPickCard: Bool {
        return border == .selected
    }

    /// True when the tile is faded: the grid shows a pick and this nominee is neither the pick nor
    /// a winner. Only the photo fades and the title turns grey; the tile can still be tapped.
    var isDimmed: Bool {
        return gridShowsPick && !showsSelection && !showsWinner
    }

    /// The spoken label for the cell, built from the title, subtitle and winner state.
    var accessibilityLabel: String {
        var label = title
        if let subtitle = subtitle {
            label += ", " + subtitle
        }
        if showsWinner {
            label += ", Winner"
        }
        return label
    }

    /// The spoken label for the play button.
    var playButtonAccessibilityLabel: String {
        return "Play trailer for " + title
    }

    /// What tapping the card does: pick while selectable, otherwise play the trailer if there is one.
    var cardTapAction: NomineePosterTapAction {
        if isSelectable {
            return .select
        }
        if hasTrailer {
            return .playTrailer
        }
        return .none
    }

    /// The spoken label for the whole card. A card that plays the trailer is labelled like the play button.
    var cardAccessibilityLabel: String {
        if cardTapAction == .playTrailer {
            return playButtonAccessibilityLabel
        }
        return accessibilityLabel
    }

    /// Extra spoken detail for a card that plays the trailer: the subtitle and the winner state, or nil when neither applies.
    var cardAccessibilityValue: String? {
        guard cardTapAction == .playTrailer else {
            return nil
        }
        var parts: [String] = []
        if let subtitle = subtitle {
            parts.append(subtitle)
        }
        if showsWinner {
            parts.append("Winner")
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// False when the card itself plays the trailer, so VoiceOver doesn't announce the same action twice.
    var playButtonIsAccessibilityElement: Bool {
        return showsPlayButton && cardTapAction != .playTrailer
    }

    /// True when tapping the card removes the pick: it is picked and voting is open. A submitted
    /// pick is removed only after the user confirms (`NomineePick.tapRemovesSubmittedPick`).
    var tapRemovesPick: Bool {
        return cardTapAction == .select && showsSelection
    }

    /// The VoiceOver hint for the card, or nil when it needs none.
    var cardAccessibilityHint: String? {
        guard tapRemovesPick else {
            return nil
        }
        return isSavedPick ? "Asks before removing your submitted pick" : "Removes your pick"
    }
}

/// How a tap on a nominee card changes the pick while voting is open.
nonisolated enum NomineePick {
    /// The pick after tapping a card.
    /// Tapping another nominee picks it. Tapping the current pick goes back to the submitted pick,
    /// or to no pick when nothing has been submitted. Tapping the submitted pick while it is the
    /// current pick changes nothing here: the sheet asks to remove it instead
    /// (`tapRemovesSubmittedPick`), and only the backend (`removeCeremonyVote`) can delete it.
    static func selection(afterTapping tappedId: String, current: String?, saved: String?) -> String? {
        if tappedId == current {
            return saved
        }
        return tappedId
    }

    /// Whether tapping a card should ask to remove the submitted pick: the tapped nominee is the
    /// submitted pick and is also the current pick (there is no unsubmitted change on top of it).
    /// Matches Android's `PickTapEffect.REMOVE_SUBMITTED`.
    static func tapRemovesSubmittedPick(tappedId: String, current: String?, saved: String?) -> Bool {
        return saved != nil && tappedId == saved && current == saved
    }

    /// Whether the grid draws a pick: the displayed pick (`displayed(...)`) is one of the category's
    /// nominees. A stale id, such as a nominee since removed, fades nothing.
    /// Matches Android's `NomineeTileFade.gridShowsPick`.
    static func showsPick(displayed: String?, nomineeIds: [String]) -> Bool {
        guard let displayed else {
            return false
        }
        return nomineeIds.contains(displayed)
    }

    /// Whether a tap on a card may change the pick: voting is open and no vote is being saved.
    /// While a vote is saving, the sheet waits for the nominee it sent to be confirmed, so a tap
    /// then would move the border away from the pick being stored.
    static func tapsEnabled(canVote: Bool, isVoting: Bool) -> Bool {
        return canVote && !isVoting
    }

    /// The nominee to draw as the user's pick. Nothing once a winner is announced (the winner's
    /// gold border takes over), only the submitted pick while voting is closed (so an unsubmitted
    /// pick never looks stored), and otherwise the current pick. Matches Android's
    /// `NomineePick.displayedPickId`.
    static func displayed(selected: String?, saved: String?, hasWinner: Bool, canVote: Bool) -> String? {
        if hasWinner {
            return nil
        }
        if !canVote {
            return saved
        }
        return selected
    }
}
