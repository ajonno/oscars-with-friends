import SwiftUI
import Kingfisher

// MARK: - Colour helpers

extension CategoryColorPair {
    /// The colour for this pair, following light and dark mode.
    var color: Color {
        Color(UIColor { traits in UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light, alpha: 1) })
    }

    /// The status tint: this colour at 10% in light mode and 16% in dark mode.
    var tint: Color {
        Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let alpha = isDark ? CategoryListPalette.tintAlphaDark : CategoryListPalette.tintAlphaLight
            return UIColor(rgb: isDark ? dark : light, alpha: CGFloat(alpha))
        })
    }
}

private extension UIColor {
    /// Makes a colour from a 0xRRGGBB value at the given alpha.
    convenience init(rgb: UInt32, alpha: CGFloat) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// The background colour of a letter poster, chosen by its colour index.
private func tileColor(_ index: Int) -> Color {
    let tiles = CategoryListPalette.posterTiles
    let hex = tiles[((index % tiles.count) + tiles.count) % tiles.count]
    return Color(UIColor(rgb: hex, alpha: 1))
}

// MARK: - Views

/// A status pill showing a glyph and label in the tone's colour on its tint, hidden from VoiceOver.
struct CategoryStatusPill: View {
    let label: String
    let glyph: CategoryStatusGlyph
    let tone: CategoryStatusTone

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: glyph.systemImageName)
            Text(label)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(CategoryListPalette.tone(tone).color)
        .padding(.vertical, 3)
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .background(Capsule().fill(CategoryListPalette.tone(tone).tint))
        .accessibilityHidden(true)
    }
}

/// The poster thumbnail on a category row: the nominee's image, a letter tile, or a dashed empty frame.
struct CategoryPosterThumb: View {
    let poster: CategoryPosterContent
    let tone: CategoryStatusTone
    let glyph: CategoryStatusGlyph

    @ScaledMetric(relativeTo: .title3) private var scaledWidth: CGFloat = 64

    /// Grows with the text size but stops at 80pt, so large text keeps room beside the poster.
    private var width: CGFloat { min(max(scaledWidth, 64), 80) }
    private var height: CGFloat { width * 1.5 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    var body: some View {
        content
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch poster {
        case .image(let url):
            KFImage(url)
                .placeholder { shape.fill(Color(UIColor.tertiarySystemFill)) }
                .fade(duration: 0.25)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipShape(shape)
        case .letter(let letter):
            shape
                .fill(tileColor(letter.colorIndex))
                .overlay {
                    Text(letter.letter)
                        .font(.system(size: width * 0.47, weight: .bold))
                        .foregroundStyle(Color.white)
                }
        case .empty:
            shape
                .strokeBorder(CategoryListPalette.tone(tone).color.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                .overlay {
                    Image(systemName: glyph.systemImageName)
                        .font(.system(size: width * 0.34, weight: .semibold))
                        .foregroundStyle(CategoryListPalette.tone(tone).color)
                }
        }
    }
}

/// A tappable category card with a poster, status pill, title, line, optional detail and a chevron.
struct CategoryCardRow: View {
    let state: CategoryRowState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                CategoryPosterThumb(poster: state.poster, tone: state.tone, glyph: state.glyph)
                VStack(alignment: .leading, spacing: 5) {
                    CategoryStatusPill(label: state.pillLabel, glyph: state.glyph, tone: state.tone)
                    Text(state.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(CategoryListPalette.primaryText.color)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(state.line)
                        .font(.callout)
                        .foregroundStyle(CategoryListPalette.primaryText.color)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = state.detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(CategoryListPalette.secondaryText.color)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(CategoryListPalette.secondaryText.color)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CategoryListPalette.card.color))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(state.accessibilityLabel))
        .accessibilityHint(Text("Shows the nominees"))
        .accessibilityAddTraits(.isButton)
    }
}

/// A horizontal row of filter chips, each with its count, and the selected chip filled.
struct CategoryFilterChips: View {
    let filters: [CategoryListFilter]
    let counts: [CategoryListFilter: Int]
    @Binding var selected: CategoryListFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters, id: \.self) { filter in
                    chip(filter)
                }
            }
            .padding(.horizontal, 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Filter categories"))
    }

    /// One filter chip: its label and count, filled when it is the selected filter.
    private func chip(_ filter: CategoryListFilter) -> some View {
        let isSelected = filter == selected
        let count = counts[filter] ?? 0
        return Button {
            selected = filter
        } label: {
            HStack(spacing: 6) {
                Text(filter.label).fontWeight(.semibold)
                Text("\(count)").fontWeight(.regular)
            }
            .font(.subheadline)
            .foregroundStyle(isSelected ? CategoryListPalette.onAccent.color : CategoryListPalette.primaryText.color)
            .padding(.horizontal, 15)
            .frame(minHeight: 36)
            .background(Capsule().fill(isSelected ? CategoryListPalette.accent.color : CategoryListPalette.card.color))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(filter.label), \(count)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }
}

/// The progress card: the picked count, a progress bar, the correct count and a link to the user's competitions.
struct CategoryProgressCard: View {
    let summary: CategoryListSummary
    let linkText: String
    let onLinkTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(summary.pickedText)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(CategoryListPalette.primaryText.color)
                Spacer(minLength: 8)
                if let correct = summary.correctText {
                    Text(correct)
                        .font(.subheadline)
                        .foregroundStyle(CategoryListPalette.secondaryText.color)
                }
            }
            Capsule()
                .fill(CategoryListPalette.track.color)
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule()
                            .fill(CategoryListPalette.accent.color)
                            .frame(width: geo.size.width * min(max(summary.fraction, 0), 1))
                    }
                }
                .padding(.top, 10)
                .accessibilityElement()
                .accessibilityLabel(Text("Categories picked"))
                .accessibilityValue(Text("\(summary.pickedCount) of \(summary.total)"))
            Button(action: onLinkTap) {
                HStack(spacing: 8) {
                    Image(systemName: "person.2")
                        .accessibilityHidden(true)
                    Text(linkText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(CategoryListPalette.accent.color)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CategoryListPalette.card.color))
    }
}

/// A card that links to joining a competition, shown when the user is not in one.
struct CategoryJoinCompetitionCard: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "person.3.fill")
                    .accessibilityHidden(true)
                Text("Join a competition to make picks")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(CategoryListPalette.secondaryText.color)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(CategoryListPalette.tone(.orange).color)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CategoryListPalette.card.color))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The empty state shown when no categories are visible, with a button to show all categories.
struct CategoryListEmptyView: View {
    let title: String
    let message: String
    let onShowAll: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(CategoryListPalette.secondaryText.color)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(CategoryListPalette.primaryText.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.body)
                .foregroundStyle(CategoryListPalette.secondaryText.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onShowAll) {
                Text("Show all categories")
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(CategoryListPalette.accent.color)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 56)
        .frame(maxWidth: .infinity)
    }
}

#Preview("Category cards") {
    let context = CategoryListContext(inCompetition: true, canVote: true)
    let votedNominees = [
        Nominee.preview(title: "Anora", subtitle: "Sean Baker"),
        Nominee.preview(title: "The Brutalist", subtitle: "Brady Corbet"),
    ]
    let openNominees = [
        Nominee.preview(title: "Conclave", subtitle: "Edward Berger"),
        Nominee.preview(title: "Emilia Pérez", subtitle: "Jacques Audiard"),
    ]
    let decidedNominees = [
        Nominee.preview(title: "A Complete Unknown", subtitle: "James Mangold"),
        Nominee.preview(title: "Wicked", subtitle: "Jon M. Chu"),
    ]
    let items = [
        CategoryListItem(
            id: "p1",
            name: "Best Picture",
            nominees: votedNominees,
            isLocked: false,
            correctNomineeIds: [],
            votedNomineeId: votedNominees[0].id
        ),
        CategoryListItem(
            id: "p2",
            name: "Best Director",
            nominees: openNominees,
            isLocked: false,
            correctNomineeIds: [],
            votedNomineeId: nil
        ),
        CategoryListItem(
            id: "p3",
            name: "Best Actor",
            nominees: decidedNominees,
            isLocked: false,
            correctNomineeIds: [decidedNominees[0].id],
            votedNomineeId: decidedNominees[1].id
        ),
    ]
    ScrollView {
        VStack(spacing: 10) {
            CategoryProgressCard(
                summary: CategoryListSummary(items: items, context: context),
                linkText: "Voting in 2 competitions",
                onLinkTap: {}
            )
            ForEach(items) { item in
                CategoryCardRow(state: CategoryRowState(item: item, context: context), action: {})
            }
        }
        .padding(16)
        .background(CategoryListPalette.page.color)
    }
}
