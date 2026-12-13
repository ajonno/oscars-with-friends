import SwiftUI
import UIKit

/// Colours for the Competitions-by-award screen. Text colours pass 4.5:1 on the cards in light and dark mode.
enum CompetitionAwardColors {
    static let secondaryText = adaptive(light: 0x6C6C70, dark: 0xAEAEB2)
    static let link = adaptive(light: 0x0A63D1, dark: 0x4DA3FF)
    /// Filled action buttons (New competition, Create Competition): white text on it passes 4.5:1.
    static let actionFill = Color(uiColor: awardRGB(0x0A63D1))
    /// The selected award chip: charcoal in light mode, near-white in dark, so it never looks like an action button.
    static let chipSelectedFill = adaptive(light: 0x1C1C1E, dark: 0xF2F2F7)
    static let chipSelectedText = adaptive(light: 0xFFFFFF, dark: 0x000000)
    static let leaderboardFill = adaptive(light: 0xFFF4CC, dark: 0x3A3220)
    static let leaderboardGlyph = adaptive(light: 0x8A6A00, dark: 0xFFD60A)
    static let inviteFill = adaptive(light: 0xE6F0FC, dark: 0x1E2F48)
    static let cardBackground = Color(.secondarySystemGroupedBackground)
    static let pageBackground = Color(.systemGroupedBackground)
    static let fallbackEventColor = Color(uiColor: awardRGB(0xC9A227))

    /// The colour for a status word.
    static func status(_ status: CompetitionStatus) -> Color {
        switch status {
        case .open: return adaptive(light: 0x1B7A36, dark: 0x32D74B)
        case .locked: return adaptive(light: 0xA84E00, dark: 0xFF9F0A)
        case .complete: return adaptive(light: 0x0A63D1, dark: 0x4DA3FF)
        case .closed: return adaptive(light: 0xC4281C, dark: 0xFF6961)
        case .inactive: return secondaryText
        }
    }

    /// The event type's colour from a hex string such as "#c9a227" or "C9A227"; gold when missing or unreadable.
    static func eventColor(hex: String?) -> Color {
        guard var text = hex?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return fallbackEventColor
        }
        if text.hasPrefix("#") {
            text.removeFirst()
        }
        guard text.count == 6, text.allSatisfy(\.isHexDigit), let value = UInt32(text, radix: 16) else {
            return fallbackEventColor
        }
        return Color(uiColor: awardRGB(value))
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in traits.userInterfaceStyle == .dark ? awardRGB(dark) : awardRGB(light) })
    }
}

/// A UIColor from 0xRRGGBB.
private func awardRGB(_ hex: UInt32) -> UIColor {
    UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

struct CompetitionSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(CompetitionAwardColors.secondaryText)
            .textCase(.uppercase)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct AwardChipButton: View {
    let chip: AwardChip
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(chip.title).fontWeight(isSelected ? .semibold : .regular)
                Text("\(chip.count)").fontWeight(.semibold).monospacedDigit()
            }
            .font(.subheadline)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(isSelected ? CompetitionAwardColors.chipSelectedFill : CompetitionAwardColors.cardBackground))
            .foregroundStyle(isSelected ? CompetitionAwardColors.chipSelectedText : Color.primary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(chip.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct AwardChipsBar: View {
    let chips: [AwardChip]
    let selected: AwardFilter
    let onSelect: (AwardFilter) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.filter) { chip in
                    AwardChipButton(chip: chip, isSelected: chip.filter == selected) {
                        onSelect(chip.filter)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 4)
    }
}

struct AwardHeaderLinkButton: View {
    let text: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(text).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right").font(.caption.weight(.bold))
            }
            .foregroundStyle(CompetitionAwardColors.link)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Picks 9/27 ›: loads the ceremony's categories and the user's ceremony votes while it is on screen.
struct AwardPicksLink: View {
    let ceremonyYear: String
    let event: String?
    let awardTitle: String
    let action: () -> Void

    @State private var categoryIds: [String]?
    @State private var votedIds: Set<String>?

    private var picked: Int? {
        if let categoryIds, let votedIds {
            return CompetitionAwardGrouping.pickedCount(categoryIds: categoryIds, votedCategoryIds: votedIds)
        }
        return nil
    }

    private var total: Int? { categoryIds?.count }

    private var loadKey: String { "\(event ?? "-")|\(ceremonyYear)" }

    var body: some View {
        AwardHeaderLinkButton(
            text: CompetitionAwardGrouping.picksText(picked: picked, total: total),
            accessibilityLabel: CompetitionAwardGrouping.linkAccessibilityLabel(.picks, picked: picked, total: total, awardTitle: awardTitle),
            action: action
        )
        .task(id: loadKey) {
            do {
                for try await categories in FirestoreService.shared.categoriesStream(for: ceremonyYear, event: event) {
                    categoryIds = categories.compactMap(\.id)
                }
            } catch {
                // Keep showing "Picks" without numbers.
            }
        }
        .task(id: loadKey) {
            do {
                for try await votes in FirestoreService.shared.myCeremonyVotesStream(ceremonyYear: ceremonyYear, event: event) {
                    votedIds = Set(votes.keys)
                }
            } catch {
                // Keep showing "Picks" without numbers.
            }
        }
    }
}

struct AwardHeaderRow: View {
    let title: String
    let subtitle: String?
    let eventColorHex: String?
    let ceremony: AwardCeremony?
    let link: AwardLink
    let onOpenCeremony: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 36

    private var eventColor: Color { CompetitionAwardColors.eventColor(hex: eventColorHex) }

    private var titleAccessibilityLabel: String {
        guard let subtitle else { return title }
        return "\(title), " + subtitle.replacingOccurrences(of: " · ", with: ", ")
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(eventColor.opacity(0.18))
                    Image(systemName: "trophy.fill")
                        .font(.system(size: iconSize * 0.45, weight: .semibold))
                        .foregroundStyle(eventColor)
                }
                .frame(width: iconSize, height: iconSize)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.primary)
                    if let subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(CompetitionAwardColors.secondaryText)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(titleAccessibilityLabel)
                .accessibilityAddTraits(.isHeader)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            linkView
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var linkView: some View {
        switch link {
        case .picks:
            if let ceremony {
                AwardPicksLink(
                    ceremonyYear: ceremony.year,
                    event: ceremony.queryEvent,
                    awardTitle: title,
                    action: onOpenCeremony
                )
            }
        case .results:
            AwardHeaderLinkButton(
                text: CompetitionAwardGrouping.resultsText,
                accessibilityLabel: CompetitionAwardGrouping.linkAccessibilityLabel(.results, picked: nil, total: nil, awardTitle: title),
                action: onOpenCeremony
            )
        case .none:
            EmptyView()
        }
    }
}

struct InviteCodeButton: View {
    let code: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "person.badge.plus").font(.footnote.weight(.semibold))
                Text(CompetitionAwardGrouping.inviteCodeText(code)).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(CompetitionAwardColors.link)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(CompetitionAwardColors.inviteFill))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(CompetitionAwardGrouping.inviteCodeAccessibilityLabel(code))
    }
}

struct LeaderboardIconButton: View {
    let competitionName: String
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 44

    var body: some View {
        Button(action: action) {
            Image(systemName: "trophy.fill")
                .font(.system(size: side * 0.4, weight: .semibold))
                .foregroundStyle(CompetitionAwardColors.leaderboardGlyph)
                .frame(width: max(44, side), height: max(44, side))
                .background(RoundedRectangle(cornerRadius: 10).fill(CompetitionAwardColors.leaderboardFill))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Leaderboard for \(competitionName)")
    }
}

struct CompetitionAwardRow: View {
    let competition: Competition
    let isOwner: Bool
    let onOpen: () -> Void
    let onLeaderboard: () -> Void
    let onInvite: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isInactive: Bool { competition.status == .inactive }
    private var detail: String {
        CompetitionAwardGrouping.rowDetail(participantCount: competition.participantCount, isOwner: isOwner)
    }
    private var statusName: String { competition.status.displayName }
    private var statusColor: Color { CompetitionAwardColors.status(competition.status) }
    private var showsInviteCode: Bool { !isInactive && !competition.inviteCode.isEmpty }
    private var rowAccessibilityLabel: String {
        "\(competition.name), \(detail.replacingOccurrences(of: " · ", with: ", ")), \(statusName)"
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 6) {
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(competition.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(isInactive ? CompetitionAwardColors.secondaryText : Color.primary)
                            .multilineTextAlignment(.leading)
                        Text("\(detail) · \(Text(statusName).fontWeight(.semibold).foregroundStyle(statusColor))")
                            .font(.subheadline)
                            .foregroundStyle(CompetitionAwardColors.secondaryText)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(rowAccessibilityLabel)
                .accessibilityHint("Opens the competition")
                .accessibilityAddTraits(.isButton)

                if showsInviteCode {
                    InviteCodeButton(code: competition.inviteCode, action: onInvite)
                }
            }
            LeaderboardIconButton(competitionName: competition.name, action: onLeaderboard)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// One award card: the header, then a row per competition.
struct AwardCardView: View {
    let group: AwardGroup<Competition>
    let subtitle: String?
    let link: AwardLink
    let eventColorHex: String?
    let currentUserId: String?
    let onOpenCeremony: () -> Void
    let onOpenCompetition: (Competition) -> Void
    let onLeaderboard: (Competition) -> Void
    let onInvite: (Competition) -> Void

    var body: some View {
        VStack(spacing: 0) {
            AwardHeaderRow(title: group.title, subtitle: subtitle, eventColorHex: eventColorHex,
                           ceremony: group.ceremony, link: link, onOpenCeremony: onOpenCeremony)
            ForEach(group.items) { competition in
                Divider().padding(.leading, 16)
                CompetitionAwardRow(
                    competition: competition,
                    isOwner: competition.createdBy == currentUserId,
                    onOpen: { onOpenCompetition(competition) },
                    onLeaderboard: { onLeaderboard(competition) },
                    onInvite: { onInvite(competition) }
                )
            }
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(CompetitionAwardColors.cardBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct CompetitionYearRow: View {
    let year: Int
    let count: Int
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(CompetitionAwardColors.link)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(year)).font(.headline).foregroundStyle(Color.primary)
                    Text(CompetitionAwardGrouping.competitionCountText(count))
                        .font(.subheadline)
                        .foregroundStyle(CompetitionAwardColors.secondaryText)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(CompetitionAwardColors.secondaryText)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(CompetitionAwardColors.cardBackground))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(String(year)), \(CompetitionAwardGrouping.competitionCountText(count))")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .accessibilityHint(isExpanded ? "Hides this year's competitions" : "Shows this year's competitions")
        .accessibilityAddTraits(.isButton)
    }
}

struct CompetitionSeasonEmptyCard: View {
    let title: String
    let message: String
    let onCreate: () -> Void
    let onJoin: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).foregroundStyle(Color.primary).accessibilityAddTraits(.isHeader)
            Text(message).font(.subheadline).foregroundStyle(CompetitionAwardColors.secondaryText)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Button(action: onCreate) {
                    Text("Create Competition")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 22).fill(CompetitionAwardColors.actionFill))
                }
                .buttonStyle(.plain)
                Button(action: onJoin) {
                    Text("Join Competition")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CompetitionAwardColors.link)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 22).fill(CompetitionAwardColors.inviteFill))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(CompetitionAwardColors.cardBackground))
    }
}

/// Places its subviews side by side in equal-width columns when every subview's single-line (ideal) width fits its column,
/// with every column as tall as the tallest; otherwise stacks them full width.
nonisolated struct EqualColumnsOrStackLayout: Layout {
    var spacing: CGFloat = 10

    /// True when each ideal width fits in one of `count` equal columns across `width`. False for no widths.
    static func fitsSideBySide(idealWidths: [CGFloat], width: CGFloat, spacing: CGFloat) -> Bool {
        guard !idealWidths.isEmpty else { return false }
        let column = (width - spacing * CGFloat(idealWidths.count - 1)) / CGFloat(idealWidths.count)
        return idealWidths.allSatisfy { $0 <= column + 0.5 }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let width = proposal.width ?? (ideal.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
        if Self.fitsSideBySide(idealWidths: ideal, width: width, spacing: spacing) {
            let column = (width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
            let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: height)
        }
        var height: CGFloat = spacing * CGFloat(subviews.count - 1)
        for index in subviews.indices {
            height += subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        if Self.fitsSideBySide(idealWidths: ideal, width: bounds.width, spacing: spacing) {
            let column = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
            let rowHeight = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
            for index in subviews.indices {
                subviews[index].place(
                    at: CGPoint(x: bounds.minX + CGFloat(index) * (column + spacing), y: bounds.minY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: column, height: rowHeight)
                )
            }
        } else {
            var y = bounds.minY
            for index in subviews.indices {
                let height = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
                subviews[index].place(
                    at: CGPoint(x: bounds.minX, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: bounds.width, height: height)
                )
                y += height + spacing
            }
        }
    }
}

/// "New competition" and "Join with code": side by side when both labels fit on one line, otherwise stacked.
struct CompetitionActionBar: View {
    let onCreate: () -> Void
    let onJoin: () -> Void

    var body: some View {
        EqualColumnsOrStackLayout(spacing: 10) {
            actionButton("New competition", systemImage: "plus", fill: CompetitionAwardColors.actionFill, foreground: Color.white, action: onCreate)
            actionButton("Join with code", systemImage: "person.badge.plus", fill: CompetitionAwardColors.inviteFill, foreground: CompetitionAwardColors.link, action: onJoin)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func actionButton(_ title: String, systemImage: String, fill: Color, foreground: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(foreground)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 12).fill(fill))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
