import SwiftUI

/// One-line prompt above the nominees when the user has no open competition for the ceremony.
struct JoinCompetitionStrip: View {
    let onGo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .font(.subheadline)
                .foregroundStyle(Color.blue)
                .accessibilityHidden(true)

            Text("Join a competition to vote")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button("Go", action: onGo)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .accessibilityLabel("Go to Competitions")
        }
    }
}

#Preview("Join competition strip") {
    List {
        Section {
            JoinCompetitionStrip(onGo: {})
        }
    }
}
