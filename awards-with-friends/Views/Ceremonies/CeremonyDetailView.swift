import SwiftUI
import Kingfisher
import FirebaseCore

extension String: @retroactive Identifiable {
    public var id: String { self }
}

extension Notification.Name {
    static let switchToCompetitionsTab = Notification.Name("switchToCompetitionsTab")
}

struct CeremonyDetailView: View {
    let ceremony: Ceremony

    @State private var categories: [Category] = []
    @State private var votes: [String: Vote] = [:] // categoryId -> Vote
    @State private var hasAnyCompetition: Bool = false  // User is in at least one competition for this ceremony
    @State private var openCompetitionCount: Int = 0    // Count of open competitions (can vote)
    @State private var isLoading = true
    @State private var error: String?
    @State private var selectedCategory: Category?
    @State private var showInviteSheet = false
    @State private var searchText = ""
    @State private var listFilter: CategoryListFilter = .all

    // Show votes if user has ANY competition for this ceremony (not just open ones)
    private var activeVotes: [String: Vote] {
        hasAnyCompetition ? votes : [:]
    }

    private var listContext: CategoryListContext {
        CategoryListContext(inCompetition: hasAnyCompetition, canVote: openCompetitionCount > 0)
    }

    private var listItems: [CategoryListItem] {
        categories.map { category in
            let categoryId = category.id ?? ""
            return CategoryListItem(
                id: categoryId,
                name: category.name,
                nominees: category.nominees,
                isLocked: category.isVotingLocked,
                correctNomineeIds: category.resolvedCorrectNomineeIds,
                votedNomineeId: activeVotes[categoryId]?.nomineeId
            )
        }
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading categories...")
            } else if categories.isEmpty {
                ContentUnavailableView(
                    "No Categories",
                    systemImage: "list.bullet.clipboard",
                    description: Text("Categories haven't been added yet")
                )
            } else {
                categoriesList
            }
        }
        .navigationTitle(ceremony.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack {
                    Text(ceremony.name)
                        .font(.headline)
                    if !categories.isEmpty {
                        Text(CategoryListLogic.headerSubtitle(items: listItems, context: listContext))
                            .font(.caption)
                            .foregroundStyle(CategoryListPalette.secondaryText.color)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showInviteSheet = true
                } label: {
                    Image(systemName: "person.2")
                        .foregroundStyle(.blue)
                }
            }
        }
        .inviteFriendsSheet(isPresented: $showInviteSheet)
        .task {
            await loadData()
        }
        .sheet(item: $selectedCategory) { category in
            CategoryViewSheet(
                category: category,
                ceremonyYear: ceremony.year,
                initialVote: votes[category.id ?? ""],
                hasActiveCompetition: openCompetitionCount > 0,
                onVoteConfirmed: { vote in
                    // Immediately update local votes so UI refreshes
                    if let categoryId = category.id {
                        votes[categoryId] = vote
                    }
                },
                onVoteRemoved: {
                    if let categoryId = category.id {
                        votes[categoryId] = nil
                    }
                }
            )
        }
    }

    private var categoriesList: some View {
        let items = listItems
        let context = listContext
        let visible = CategoryListLogic.visibleItems(items, filter: listFilter, query: searchText, context: context)
        let filters = CategoryListLogic.visibleFilters(items: items, selected: listFilter, context: context)
        var counts: [CategoryListFilter: Int] = [:]
        for filter in CategoryListFilter.allCases {
            counts[filter] = CategoryListLogic.count(filter, items: items, query: searchText, context: context)
        }
        return ScrollView {
            LazyVStack(spacing: 10) {
                CategoryFilterChips(filters: filters, counts: counts, selected: $listFilter)

                Group {
                    if context.inCompetition {
                        CategoryProgressCard(
                            summary: CategoryListSummary(items: items, context: context),
                            linkText: CategoryListLogic.competitionLinkText(openCompetitionCount: openCompetitionCount),
                            onLinkTap: showCompetitions
                        )
                    } else {
                        CategoryJoinCompetitionCard(onTap: showCompetitions)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)

                if visible.isEmpty {
                    CategoryListEmptyView(
                        title: CategoryListLogic.emptyTitle(query: searchText, filter: listFilter),
                        message: CategoryListLogic.emptyMessage(query: searchText, filter: listFilter)
                    ) {
                        searchText = ""
                        listFilter = .all
                    }
                } else {
                    ForEach(visible) { item in
                        CategoryCardRow(state: CategoryRowState(item: item, context: context)) {
                            selectedCategory = categories.first { $0.id == item.id }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(CategoryListPalette.page.color)
        .scrollDismissesKeyboard(.immediately)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search categories and nominees"
        )
    }

    private func showCompetitions() {
        NotificationCenter.default.post(name: .switchToCompetitionsTab, object: nil)
    }

    private func loadData() async {
        // Listen for categories
        Task {
            do {
                for try await updatedCategories in FirestoreService.shared.categoriesStream(for: ceremony.year, event: ceremony.event) {
                    categories = updatedCategories.sorted { $0.displayOrder < $1.displayOrder }
                    if isLoading {
                        isLoading = false
                    }
                }
            } catch {
                self.error = error.localizedDescription
                isLoading = false
            }
        }

        // Listen for votes
        Task {
            do {
                for try await updatedVotes in FirestoreService.shared.myCeremonyVotesStream(ceremonyYear: ceremony.year, event: ceremony.event) {
                    votes = updatedVotes
                }
            } catch {
                // Handle silently
            }
        }

        // Listen for competitions count
        Task {
            do {
                for try await competitions in FirestoreService.shared.myCompetitionsStream() {
                    // All competitions for this ceremony (to show votes)
                    let allForCeremony = competitions.filter { comp in
                        guard comp.ceremonyYear == ceremony.year && comp.status != .inactive else {
                            return false
                        }
                        // Match by event (nil matches anything)
                        if let compEvent = comp.event, let ceremonyEvent = ceremony.event {
                            return compEvent == ceremonyEvent
                        }
                        return true // Either event is nil, allow match
                    }
                    hasAnyCompetition = !allForCeremony.isEmpty

                    // Only open competitions (to enable voting)
                    let openForCeremony = allForCeremony.filter { $0.status == .open }
                    openCompetitionCount = openForCeremony.count
                }
            } catch {
                // Handle silently
            }
        }
    }
}

struct CategoryViewSheet: View {
    let category: Category
    let ceremonyYear: String
    let initialVote: Vote?
    let hasActiveCompetition: Bool
    var onVoteConfirmed: ((Vote) -> Void)?  // Callback to notify parent of confirmed vote
    var onVoteRemoved: (() -> Void)?  // Callback to notify parent the submitted pick was removed

    @Environment(\.dismiss) private var dismiss
    @State private var currentVote: Vote?
    @State private var selectedNomineeId: String?
    @State private var isVoting = false
    @State private var error: String?
    /// Bumped on each confirmed save or removal, to play the success haptic. A counter, not a Bool,
    /// because the sheet now stays open after a removal and may save again.
    @State private var successFeedbackCount = 0
    /// True once a removal has finished in this sheet; the "Pick removed" notice shows until a new pick.
    @State private var justRemovedPick = false
    /// The time of the vote being removed, so a stale listener update can't bring it back.
    @State private var removedVotedAt: Date?
    @State private var pendingNomineeId: String?  // The nominee we're waiting to confirm
    @State private var trailerYouTubeId: String?
    @State private var showDiscardAlert = false
    @State private var showRemoveAlert = false
    /// True from asking the backend to remove the submitted pick until the listener sees it gone.
    @State private var pendingRemoval = false

    private var usesDesktopTrailerControls: Bool {
#if targetEnvironment(macCatalyst)
        true
#else
        ProcessInfo.processInfo.isiOSAppOnMac
#endif
    }

    private var desktopTrailerBinding: Binding<String?> {
        usesDesktopTrailerControls ? $trailerYouTubeId : .constant(nil)
    }

    private var mobileTrailerBinding: Binding<String?> {
        usesDesktopTrailerControls ? .constant(nil) : $trailerYouTubeId
    }

    private var canVote: Bool {
        !category.isVotingLocked && !category.hasWinner && hasActiveCompetition
    }

    /// Voting would be open, but the user has no open competition for this ceremony.
    private var showsJoinCompetitionStrip: Bool {
        !category.hasWinner && !category.isVotingLocked && !hasActiveCompetition
    }

    private var hasChanges: Bool {
        selectedNomineeId != nil && selectedNomineeId != currentVote?.nomineeId
    }

    var body: some View {
        NavigationStack {
            List {
                // Status Section
                if category.isVotingLocked && !category.hasWinner {
                    Section {
                        Label("Voting is locked for this category", systemImage: "lock.fill")
                            .foregroundStyle(.orange)
                    }
                }

                // Winner Section
                if category.hasWinner, let winner = category.winner {
                    Section {
                        VStack(spacing: 12) {
                            HStack {
                                Text("Winner -")
                                Image(systemName: "trophy.fill")
                                    .foregroundStyle(.yellow)
                                Text(winner.title)
                            }
                            .font(.headline)
                            .fontWeight(.semibold)

                            if let subtitle = winner.subtitle {
                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            if let url = URL(string: winner.imageUrl) {
                                KFImage(NomineeImageURL.displayURL(for: url))
                                    .placeholder {
                                        ProgressView()
                                            .frame(height: 200)
                                    }
                                    .fade(duration: 0.25)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxHeight: 250)
                                    .cornerRadius(12)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                }

                // Join Competition Prompt
                if showsJoinCompetitionStrip {
                    Section {
                        JoinCompetitionStrip {
                            dismiss()
                            NotificationCenter.default.post(name: .switchToCompetitionsTab, object: nil)
                        }
                    }
                }

                // Pick removed: the sheet stays open so the user can choose again.
                if PickSheet.showsPickRemovedNotice(justRemoved: justRemovedPick, selectedId: selectedNomineeId) {
                    Section {
                        Label {
                            Text(PickRemovalText.removedNotice)
                                .foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(NomineePosterColors.selected)
                                .accessibilityHidden(true)
                        }
                    }
                }

                // Nominees Section
                Section {
                    if category.nominees.isEmpty {
                        Text("No nominees available")
                            .foregroundStyle(.secondary)
                    } else {
                        ListCornerSpacerRow()
                        NomineePosterGrid(
                            nominees: category.nominees,
                            selectedNomineeId: NomineePick.displayed(
                                selected: selectedNomineeId,
                                saved: currentVote?.nomineeId,
                                hasWinner: category.hasWinner,
                                canVote: canVote
                            ),
                            savedNomineeId: currentVote?.nomineeId,
                            isLocked: !canVote,
                            isWinner: { category.isCorrectNominee($0) },
                            onSelect: { nominee in
                                guard NomineePick.tapsEnabled(canVote: canVote, isVoting: isVoting) else { return }
                                if NomineePick.tapRemovesSubmittedPick(
                                    tappedId: nominee.id,
                                    current: selectedNomineeId,
                                    saved: currentVote?.nomineeId
                                ) {
                                    showRemoveAlert = true
                                    return
                                }
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedNomineeId = NomineePick.selection(
                                        afterTapping: nominee.id,
                                        current: selectedNomineeId,
                                        saved: currentVote?.nomineeId
                                    )
                                }
                            },
                            onPlayTrailer: { nominee in
                                trailerYouTubeId = nominee.trailerYouTubeId?
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                            },
                            playButtonPlacement: BestPictureCategory.matches(categoryName: category.name) ? .center : .corner,
                            isRemoving: pendingRemoval
                        )
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        ListCornerSpacerRow()
                    }
                } header: {
                    Text(canVote ? "Select your prediction" : "Nominees")
                }

                // Error Section
                if let error {
                    Section {
                        Text(error)
                            .foregroundStyle(.red)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if canVote {
                    let content = PickSheet.submitButton(isVoting: isVoting, isRemoving: pendingRemoval, hasSubmittedVote: currentVote != nil)
                    Group {
                        if case .spinner(let label?) = content {
                            // While the pick is removed this is a status, not a button: a disabled
                            // button's label is dimmed below 4.5:1, and there is nothing to tap.
                            HStack(spacing: 10) {
                                ProgressView()
                                    .tint(Color.primary)
                                Text(label)
                                    .fontWeight(.semibold)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.gray.opacity(0.4))
                            .foregroundStyle(Color.primary)
                            .cornerRadius(12)
                            .accessibilityElement(children: .combine)
                        } else {
                            Button {
                                Task {
                                    await castVote()
                                }
                            } label: {
                                HStack {
                                    Spacer()
                                    if case .text(let text) = content {
                                        Text(text)
                                            .fontWeight(.semibold)
                                    } else {
                                        ProgressView()
                                            .tint(.white)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 14)
                                .background(
                                    hasChanges && !isVoting
                                        ? Color.blue
                                        : Color.gray.opacity(0.4)
                                )
                                .foregroundStyle(.white)
                                .cornerRadius(12)
                            }
                            .buttonStyle(.plain)
                            .disabled(!hasChanges || isVoting)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.bar)
                }
            }
            // Lets ListCornerSpacerRow be zero height (the setting only works on the List itself).
            .environment(\.defaultMinListRowHeight, 0)
            .navigationTitle(category.name)
            .navigationBarTitleDisplayMode(.inline)
            .contentMargins(.top, category.hasWinner || showsJoinCompetitionStrip ? 8 : -10, for: .scrollContent)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        if hasChanges {
                            showDiscardAlert = true
                        } else {
                            dismiss()
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .alert("Unsaved Changes", isPresented: $showDiscardAlert) {
            Button("Discard", role: .destructive) {
                dismiss()
            }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("You have unsaved changes. Are you sure you want to leave?")
        }
        .alert("Remove your pick?", isPresented: $showRemoveAlert) {
            Button("Remove", role: .destructive) {
                Task {
                    await removeVote()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your pick for \(category.name) will be removed from all your competitions for this ceremony. You can pick again until voting closes.")
        }
        .onAppear {
            // Initialize from passed data
            currentVote = initialVote
            selectedNomineeId = initialVote?.nomineeId
        }
        .task {
            // Set up live vote listener for this category
            guard let categoryId = category.id else { return }
            do {
                for try await vote in FirestoreService.shared.myCategoryVoteStream(
                    ceremonyYear: ceremonyYear,
                    categoryId: categoryId,
                    event: category.event
                ) {
                    // A stale copy of the vote being removed must not bring the pick back, whether
                    // the removal is still running or has finished (the sheet stays open).
                    if PickSheet.isStaleRemovedVote(votedAt: vote?.votedAt.dateValue(), removedVotedAt: removedVotedAt) {
                        continue
                    }
                    if vote == nil {
                        removedVotedAt = nil
                    }
                    currentVote = vote
                    // While a removal is pending, keep the selection until the vote is gone.
                    if pendingRemoval {
                        if vote == nil {
                            finishRemoval()
                        }
                        continue
                    }
                    // If we have no selection yet, use the vote's nominee
                    if selectedNomineeId == nil {
                        selectedNomineeId = vote?.nomineeId
                    }
                    // Check if we were waiting for this vote to be confirmed
                    if let pending = pendingNomineeId, let confirmedVote = vote, confirmedVote.nomineeId == pending {
                        // Vote confirmed! Notify parent and dismiss the sheet
                        successFeedbackCount += 1
                        pendingNomineeId = nil
                        isVoting = false
                        onVoteConfirmed?(confirmedVote)
                        try? await Task.sleep(for: .milliseconds(200))
                        dismiss()
                    }
                }
            } catch {
                // Handle silently
            }
        }
        .sensoryFeedback(.success, trigger: successFeedbackCount)
        .sheet(item: desktopTrailerBinding) { youtubeId in
            TrailerPlayerView(
                youTubeId: youtubeId,
                allowsDesktopFullscreenTransition: true
            )
        }
        .fullScreenCover(item: mobileTrailerBinding) { youtubeId in
            TrailerPlayerView(youTubeId: youtubeId)
        }
    }

    /// Asks the backend to remove the submitted pick, then waits for the listener to see it gone.
    /// The sheet stays open afterwards, so the user can pick again.
    private func removeVote() async {
        guard let categoryId = category.id, currentVote != nil else { return }

        isVoting = true
        error = nil
        pendingRemoval = true
        justRemovedPick = false
        removedVotedAt = currentVote?.votedAt.dateValue()
        AccessibilityNotification.Announcement(PickRemovalText.removingSubtitle).post()

        do {
            try await CloudFunctionsService.shared.removeCeremonyVote(
                ceremonyYear: ceremonyYear,
                categoryId: categoryId
            )
            // The .task listener finishes the removal once the vote is gone; finish anyway after
            // 5 seconds, since the cloud function succeeded.
            Task {
                try? await Task.sleep(for: .seconds(5))
                if pendingRemoval {
                    finishRemoval()
                }
            }
        } catch {
            self.error = error.localizedDescription
            pendingRemoval = false
            isVoting = false
            removedVotedAt = nil
        }
    }

    /// Clears the pick locally once the removal is confirmed (or timed out), tells the parent, and
    /// keeps the sheet open with the "Pick removed" notice.
    private func finishRemoval() {
        pendingRemoval = false
        currentVote = nil
        selectedNomineeId = nil
        isVoting = false
        justRemovedPick = true
        successFeedbackCount += 1
        onVoteRemoved?()
        AccessibilityNotification.Announcement(PickRemovalText.removedNotice).post()
    }

    private func castVote() async {
        guard let nomineeId = selectedNomineeId,
              let categoryId = category.id else { return }

        isVoting = true
        error = nil
        pendingNomineeId = nomineeId  // Mark which nominee we're waiting to confirm

        do {
            _ = try await CloudFunctionsService.shared.castCeremonyVote(
                ceremonyYear: ceremonyYear,
                categoryId: categoryId,
                nomineeId: nomineeId
            )
            // Don't dismiss here - wait for the vote listener to confirm
            // The .task listener will detect the vote and dismiss

            // Add a timeout in case the listener doesn't catch it
            Task {
                try? await Task.sleep(for: .seconds(5))
                if pendingNomineeId != nil {
                    // Timeout - dismiss anyway since cloud function succeeded
                    pendingNomineeId = nil
                    isVoting = false
                    dismiss()
                }
            }
        } catch {
            self.error = error.localizedDescription
            pendingNomineeId = nil
            isVoting = false
        }
    }
}

/// An invisible, zero-height List row. The List clips the first and last rows of a section to
/// the section's rounded corners, which cut off the border of a picked poster in the grid's
/// corners. One of these above and one below the grid keep it off those corners. It needs
/// `.environment(\.defaultMinListRowHeight, 0)` on the List, or it takes a full row's height.
private struct ListCornerSpacerRow: View {
    var body: some View {
        Color.clear
            .frame(height: 0)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

#Preview("Category Vote Sheet") {
    CategoryVoteSheetPreview()
}

private struct CategoryVoteSheetPreview: View {
    @State private var selectedNomineeId: String? = nil

    private let category = Category.preview(name: "Best Picture")

    var body: some View {
        NavigationStack {
            List {
                Section {
                    JoinCompetitionStrip(onGo: {})
                }

                Section {
                    ListCornerSpacerRow()
                    NomineePosterGrid(
                        nominees: category.nominees,
                        selectedNomineeId: selectedNomineeId,
                        isLocked: false,
                        isWinner: { _ in false },
                        onSelect: { nominee in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedNomineeId = nominee.id
                            }
                        },
                        onPlayTrailer: { _ in }
                    )
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    ListCornerSpacerRow()
                } header: {
                    Text("Select your prediction")
                }
            }
            .environment(\.defaultMinListRowHeight, 0)
            .navigationTitle("Best Picture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {}
                }
            }
        }
    }
}
