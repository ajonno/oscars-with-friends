import SwiftUI

/// Branded pre-permission screen shown (as a sheet) before the iOS notification alert, so the system
/// prompt arrives with context. Pure view: the caller owns the decision logic and the permission request.
struct NotificationPromptView: View {
    /// True while the system permission alert is up; both buttons are disabled and the primary shows a spinner.
    let isRequesting: Bool
    let onTurnOn: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                illustration
                headline
                benefitsCard
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            buttons
        }
    }

    private var illustration: some View {
        ZStack {
            Circle()
                .fill(Color.yellow.opacity(0.18))
                .frame(width: 132, height: 132)

            Image(systemName: "trophy.fill")
                .font(.system(size: 60))
                .foregroundStyle(.yellow.gradient)

            Image(systemName: "bell.badge.fill")
                .font(.system(size: 24, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.red, .white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.blue))
                .overlay(Circle().stroke(Color(.systemGroupedBackground), lineWidth: 4))
                .offset(x: 44, y: -44)
        }
        .accessibilityHidden(true)
    }

    private var headline: some View {
        VStack(spacing: 10) {
            Text("Never miss a moment")
                .font(.largeTitle)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text("Turn on notifications and we'll let you know when it matters.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var benefitsCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Each row maps to a push the backend actually sends (functions/src); keep them in step,
            // and in the same order and words as Android's NotificationPermissionOverlay.
            // `player_joined` ("New Player Joined!")
            BenefitRow(
                icon: "person.2.fill",
                tint: .blue,
                title: "Friends joining",
                detail: "See when someone joins your competition."
            )

            // `new_ceremony` ("New Award Show Added!")
            BenefitRow(
                icon: "trophy.fill",
                tint: .yellow,
                title: "New award shows",
                detail: "Know as soon as a show opens for picks."
            )

            // `voting_locked` ("Voting Has Closed!")
            BenefitRow(
                icon: "lock.fill",
                tint: .indigo,
                title: "Voting closed",
                detail: "Find out when picks lock for a ceremony."
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            Button(action: onTurnOn) {
                ZStack {
                    Text("Turn on notifications")
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                        .opacity(isRequesting ? 0 : 1)

                    if isRequesting {
                        ProgressView()
                            .tint(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isRequesting)
            .accessibilityIdentifier("notificationPrompt.turnOn")

            VStack(spacing: 4) {
                // Frame and content shape go inside the label so the whole row (>= 44 pt) is tappable.
                Button(action: onNotNow) {
                    Text("Not now")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isRequesting)
                .accessibilityIdentifier("notificationPrompt.notNow")

                // Same footnote as Android. True because ProfileView has a Notifications row
                // (see NotificationRowState); keep the two in step.
                Text("You can change this anytime in Profile.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("notificationPrompt.footnote")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        // The buttons are pinned outside the scroll view, so cap their growth to leave room for the content.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct BenefitRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the icon sits above the text so the text keeps the full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))

        layout {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
                // Fixed column keeps the icons aligned; at accessibility sizes the glyph outgrows it.
                .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Notification prompt") {
    Color.clear.sheet(isPresented: .constant(true)) {
        NotificationPromptView(isRequesting: false, onTurnOn: {}, onNotNow: {})
    }
}

#Preview("Requesting") {
    NotificationPromptView(isRequesting: true, onTurnOn: {}, onNotNow: {})
}
