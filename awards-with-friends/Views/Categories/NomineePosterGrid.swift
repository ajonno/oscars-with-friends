import SwiftUI
import Kingfisher

/// Where the trailer play button sits on the poster.
enum NomineePlayButtonPlacement {
    /// Bottom-right corner (default).
    case corner
    /// Centre of the poster, larger. Used for Best Picture categories.
    case center
}

/// Sizes for the nominee poster grid.
/// The pick is a green card around the whole tile: 3 pt poster border, 3 pt card border, 14 pt card
/// corners and 8 pt padding in every tile; when a pick is shown, the other tiles' photos fade to 40%.
/// Android (`NomineeGridMetrics`) copies these; its column width, spacing and corner radius follow
/// Material defaults (140 dp columns, 12 / 16 dp spacing, 10 dp corners).
/// The tap rules, including asking to remove a submitted pick, are on `NomineePick` in NomineePosterCellState.swift.
enum NomineePosterMetrics {
    static let posterAspectRatio: CGFloat = 5.0 / 7.0   // width / height
    static let cornerRadius: CGFloat = 8
    static let borderWidth: CGFloat = 2
    static let badgeDiameter: CGFloat = 24
    static let badgeGlyphSize: CGFloat = 12
    static let badgeRingWidth: CGFloat = 1.5
    static let badgeInset: CGFloat = 6
    static let selectedBorderWidth: CGFloat = 3   // the pick's poster border, inside the green pick card
    static let selectedBadgeDiameter: CGFloat = 28
    static let selectedBadgeGlyphSize: CGFloat = 14
    static let playDiameter: CGFloat = 36
    static let playTapTarget: CGFloat = 44
    static let playGlyphSize: CGFloat = 15
    static let centerPlayDiameter: CGFloat = 48
    static let centerPlayGlyphSize: CGFloat = 20
    static let photoToTextSpacing: CGFloat = 8
    static let titleToSubtitleSpacing: CGFloat = 2
    static let columnMinimum: CGFloat = 135
    static let columnMaximum: CGFloat = 240
    static let columnSpacing: CGFloat = 12
    static let rowSpacing: CGFloat = 20
    /// Padding inside every tile, so the pick card fits inside the tile and all tiles line up.
    static let tilePadding: CGFloat = 8
    static let pickCardCornerRadius: CGFloat = 14
    static let pickCardBorderWidth: CGFloat = 3
    /// Opacity of a faded tile's photo (`NomineePosterCellState.isDimmed`).
    static let dimmedPosterOpacity: Double = 0.4
}

/// Colours for the nominee poster grid. Android copies these values.
enum NomineePosterColors {
    /// Pick green: #34C759 in light mode, #30D158 in dark mode. Bright, so it stands out against
    /// the photo (about 6:1 on a dark poster).
    static let selected = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x30 / 255.0, green: 0xD1 / 255.0, blue: 0x58 / 255.0, alpha: 1)
            : UIColor(red: 0x34 / 255.0, green: 0xC7 / 255.0, blue: 0x59 / 255.0, alpha: 1)
    })
    /// Black tick on the pick green: about 9.5:1 in light mode and 10:1 in dark mode (white is about 2:1).
    static let selectedBadgeGlyph = Color.black
    /// The pick card's fill: the pick green at 16% in light mode, 18% in dark mode.
    static let pickCardFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x30 / 255.0, green: 0xD1 / 255.0, blue: 0x58 / 255.0, alpha: 0.18)
            : UIColor(red: 0x34 / 255.0, green: 0xC7 / 255.0, blue: 0x59 / 255.0, alpha: 0.16)
    })
    /// Title and subtitle on the pick card: #166534 in light mode (about 5.7:1 on the card),
    /// #30D158 in dark mode (about 5.9:1 or more).
    static let pickText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x30 / 255.0, green: 0xD1 / 255.0, blue: 0x58 / 255.0, alpha: 1)
            : UIColor(red: 0x16 / 255.0, green: 0x65 / 255.0, blue: 0x34 / 255.0, alpha: 1)
    })
    /// Title of a faded tile: a grey that still reads at 4.5:1 or more (#6C6C70 in light mode,
    /// 4.7:1 on #F2F2F7; #8E8E93 in dark mode, 5.2:1 on #1C1C1E).
    static let dimmedTitle = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x8E / 255.0, green: 0x8E / 255.0, blue: 0x93 / 255.0, alpha: 1)
            : UIColor(red: 0x6C / 255.0, green: 0x6C / 255.0, blue: 0x70 / 255.0, alpha: 1)
    })
    static let winnerGold = Color(red: 0.831, green: 0.627, blue: 0.090) // #D4A017
    static let badgeGlyph = Color.white
    static let badgeRing = Color.white
    static let badgeShadow = Color.black.opacity(0.3)
    static let playFill = Color.black.opacity(0.55)
    static let playRing = Color.white.opacity(0.9)
    static let placeholderFill = Color.gray.opacity(0.2)
}

/// One nominee tile in the poster grid: poster, title, optional subtitle and an optional trailer button.
struct NomineePosterCell: View {
    let state: NomineePosterCellState
    let onSelect: () -> Void
    let onPlayTrailer: () -> Void
    var playButtonPlacement: NomineePlayButtonPlacement = .corner

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        cellContent
            .overlay(alignment: .top) {
                if state.showsPlayButton {
                    playButtonLayer
                        .padding(NomineePosterMetrics.tilePadding)
                        .accessibilityHidden(!state.playButtonIsAccessibilityElement)
                }
            }
    }

    @ViewBuilder
    private var cellContent: some View {
        switch state.cardTapAction {
        case .select:
            Button(action: onSelect) {
                card
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.cardAccessibilityLabel)
            .accessibilityAddTraits(state.showsSelection ? .isSelected : [])
            .accessibilityHint(state.cardAccessibilityHint ?? "")
        case .playTrailer:
            Button(action: onPlayTrailer) {
                card
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.cardAccessibilityLabel)
            .accessibilityValue(state.cardAccessibilityValue ?? "")
            // A locked category still shows the submitted pick, so VoiceOver says "Selected" too.
            .accessibilityAddTraits(state.showsSelection ? .isSelected : [])
        case .none:
            card
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(state.cardAccessibilityLabel)
                .accessibilityAddTraits(state.showsSelection ? .isSelected : [])
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: NomineePosterMetrics.photoToTextSpacing) {
            poster
            VStack(alignment: .leading, spacing: NomineePosterMetrics.titleToSubtitleSpacing) {
                Text(state.title)
                    .font(.headline)
                    .foregroundStyle(titleColor)
                    .lineLimit(titleLineLimit)
                    .multilineTextAlignment(.leading)
                if let subtitle = state.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(subtitleStyle)
                        .lineLimit(subtitleLineLimit)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(NomineePosterMetrics.tilePadding)
        .background {
            if state.showsPickCard {
                pickCardShape
                    .fill(NomineePosterColors.pickCardFill)
                    .overlay(
                        pickCardShape.strokeBorder(NomineePosterColors.selected, lineWidth: NomineePosterMetrics.pickCardBorderWidth)
                    )
            }
        }
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.2), value: state.showsPickCard)
        .animation(.easeInOut(duration: 0.2), value: state.isDimmed)
    }

    /// Green on the pick card, grey on a faded tile, otherwise the normal text colour.
    private var titleColor: Color {
        if state.showsPickCard {
            return NomineePosterColors.pickText
        }
        if state.isDimmed {
            return NomineePosterColors.dimmedTitle
        }
        return Color.primary
    }

    /// Green on the pick card, otherwise secondary.
    private var subtitleStyle: AnyShapeStyle {
        state.showsPickCard ? AnyShapeStyle(NomineePosterColors.pickText) : AnyShapeStyle(HierarchicalShapeStyle.secondary)
    }

    private var pickCardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: NomineePosterMetrics.pickCardCornerRadius, style: .continuous)
    }

    private var titleLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 4 : 2 }

    private var subtitleLineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 3 : 2 }

    private var posterShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: NomineePosterMetrics.cornerRadius, style: .continuous)
    }

    private var poster: some View {
        Color.clear
            .aspectRatio(NomineePosterMetrics.posterAspectRatio, contentMode: .fit)
            .background(NomineePosterColors.placeholderFill)
            .overlay { posterImage }
            .clipShape(posterShape)
            .opacity(state.isDimmed ? NomineePosterMetrics.dimmedPosterOpacity : 1)
            .contentShape(posterShape)
            .overlay { borderOverlay }
            .overlay(alignment: .topLeading) {
                if state.showsSelection {
                    badge(
                        systemName: "checkmark",
                        fill: NomineePosterColors.selected,
                        glyph: NomineePosterColors.selectedBadgeGlyph,
                        diameter: NomineePosterMetrics.selectedBadgeDiameter,
                        glyphSize: NomineePosterMetrics.selectedBadgeGlyphSize
                    )
                        .padding(NomineePosterMetrics.badgeInset)
                }
            }
            .overlay(alignment: .topTrailing) {
                if state.showsWinner {
                    badge(systemName: "trophy.fill", fill: NomineePosterColors.winnerGold)
                        .padding(NomineePosterMetrics.badgeInset)
                }
            }
    }

    @ViewBuilder
    private var posterImage: some View {
        if let url = state.imageURL {
            KFImage(url)
                .placeholder { placeholderIcon }
                .fade(duration: 0.25)
                .resizable()
                .scaledToFill()
        } else {
            placeholderIcon
        }
    }

    private var placeholderIcon: some View {
        Image(systemName: "photo")
            .font(.title2)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var borderOverlay: some View {
        switch state.border {
        case .none:
            EmptyView()
        case .selected:
            posterShape.strokeBorder(NomineePosterColors.selected, lineWidth: NomineePosterMetrics.selectedBorderWidth)
        case .winner:
            posterShape.strokeBorder(NomineePosterColors.winnerGold, lineWidth: NomineePosterMetrics.borderWidth)
        }
    }

    private func badge(
        systemName: String,
        fill: Color,
        glyph: Color = NomineePosterColors.badgeGlyph,
        diameter: CGFloat = NomineePosterMetrics.badgeDiameter,
        glyphSize: CGFloat = NomineePosterMetrics.badgeGlyphSize
    ) -> some View {
        Image(systemName: systemName)
            .font(.system(size: glyphSize, weight: .bold))
            .foregroundStyle(glyph)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(NomineePosterColors.badgeRing, lineWidth: NomineePosterMetrics.badgeRingWidth))
            .shadow(color: NomineePosterColors.badgeShadow, radius: 2, x: 0, y: 1)
            .accessibilityHidden(true)
    }

    private var playButtonLayer: some View {
        Color.clear
            .aspectRatio(NomineePosterMetrics.posterAspectRatio, contentMode: .fit)
            .allowsHitTesting(false)
            .overlay(alignment: playButtonPlacement == .center ? .center : .bottomTrailing) {
                switch playButtonPlacement {
                case .corner:
                    cornerPlayButton
                case .center:
                    centerPlayButton
                }
            }
    }

    private var cornerPlayButton: some View {
        Button(action: onPlayTrailer) {
            Image(systemName: "play.fill")
                .font(.system(size: NomineePosterMetrics.playGlyphSize, weight: .semibold))
                .foregroundStyle(Color.white)
                .offset(x: 1.5)
                .frame(width: NomineePosterMetrics.playDiameter, height: NomineePosterMetrics.playDiameter)
                .background(Circle().fill(NomineePosterColors.playFill))
                .overlay(Circle().strokeBorder(NomineePosterColors.playRing, lineWidth: NomineePosterMetrics.badgeRingWidth))
                .frame(width: NomineePosterMetrics.playTapTarget, height: NomineePosterMetrics.playTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.playButtonAccessibilityLabel)
        .padding(NomineePosterMetrics.badgeInset - (NomineePosterMetrics.playTapTarget - NomineePosterMetrics.playDiameter) / 2)
    }

    private var centerPlayButton: some View {
        Button(action: onPlayTrailer) {
            Image(systemName: "play.fill")
                .font(.system(size: NomineePosterMetrics.centerPlayGlyphSize, weight: .semibold))
                .foregroundStyle(Color.white)
                .offset(x: 2)
                .frame(width: NomineePosterMetrics.centerPlayDiameter, height: NomineePosterMetrics.centerPlayDiameter)
                .background(Circle().fill(NomineePosterColors.playFill))
                .overlay(Circle().strokeBorder(NomineePosterColors.playRing, lineWidth: NomineePosterMetrics.badgeRingWidth))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.playButtonAccessibilityLabel)
    }
}

/// Adaptive grid of nominee poster tiles, one tile per nominee.
struct NomineePosterGrid: View {
    let nominees: [Nominee]
    /// The nominee to draw as the user's pick (see `NomineePick.displayed`).
    let selectedNomineeId: String?
    /// The pick already submitted for this category, if any. Tapping it doesn't remove it.
    var savedNomineeId: String? = nil
    let isLocked: Bool
    let isWinner: (String) -> Bool
    let onSelect: (Nominee) -> Void
    let onPlayTrailer: (Nominee) -> Void
    var playButtonPlacement: NomineePlayButtonPlacement = .corner

    private let columns = [
        GridItem(
            .adaptive(minimum: NomineePosterMetrics.columnMinimum, maximum: NomineePosterMetrics.columnMaximum),
            spacing: NomineePosterMetrics.columnSpacing,
            alignment: .top
        )
    ]

    var body: some View {
        let gridShowsPick = NomineePick.showsPick(displayed: selectedNomineeId, nomineeIds: nominees.map(\.id))
        LazyVGrid(columns: columns, alignment: .leading, spacing: NomineePosterMetrics.rowSpacing) {
            ForEach(nominees) { nominee in
                NomineePosterCell(
                    state: cellState(for: nominee, gridShowsPick: gridShowsPick),
                    onSelect: { onSelect(nominee) },
                    onPlayTrailer: { onPlayTrailer(nominee) },
                    playButtonPlacement: playButtonPlacement
                )
            }
        }
    }

    private func cellState(for nominee: Nominee, gridShowsPick: Bool) -> NomineePosterCellState {
        let nomineeId: String = nominee.id
        return NomineePosterCellState(
            nominee: nominee,
            isSelected: selectedNomineeId == nomineeId,
            isWinner: isWinner(nomineeId),
            isLocked: isLocked,
            isSavedPick: savedNomineeId == nomineeId,
            gridShowsPick: gridShowsPick
        )
    }
}

#Preview("Nominee poster grid") {
    let nominees = Nominee.previewList
    ScrollView {
        NomineePosterGrid(
            nominees: nominees,
            selectedNomineeId: nominees.first?.id,
            isLocked: false,
            isWinner: { _ in false },
            onSelect: { _ in },
            onPlayTrailer: { _ in }
        )
        .padding(16)
    }
}

#Preview("Nominee poster grid – Best Picture") {
    let nominees = Nominee.previewList
    ScrollView {
        NomineePosterGrid(
            nominees: nominees,
            selectedNomineeId: nominees.first?.id,
            isLocked: false,
            isWinner: { _ in false },
            onSelect: { _ in },
            onPlayTrailer: { _ in },
            playButtonPlacement: .center
        )
        .padding(16)
    }
}
