import SwiftUI
import FirebaseAuth
import FirebaseCore

enum CompetitionFilter: String, CaseIterable {
    case all = "All"
    case mine = "Mine"
    case joined = "Joined"
}

struct HomeView: View {
    @State private var competitions: [Competition] = []
    @State private var isLoading = true
    @State private var showCreateCompetition = false
    @State private var showJoinCompetition = false
    @State private var showPaywall = false
    @State private var selectedCompetition: Competition?
    @State private var leaderboardCompetition: Competition?
    @State private var shareCompetition: Competition?
    @State private var error: String?
    @State private var filter: CompetitionFilter = .all
    @State private var refreshTrigger = UUID()
    @Environment(\.scenePhase) private var scenePhase
    @State private var ceremonies: [Ceremony] = []
    @State private var selectedAward: AwardFilter = .all
    /// Earlier years the user has opened. Kept while the app runs; empty on launch.
    @State private var expandedYears: Set<Int> = []
    @State private var today = Date()
    @State private var selectedCeremony: Ceremony?

    private var storeService: StoreService { StoreService.shared }
    private var configService: ConfigService { ConfigService.shared }
    private var router: NotificationRouter { NotificationRouter.shared }

    private var canAccessCompetitions: Bool {
        // If payment is not required, always allow
        if !configService.requiresPaymentForCompetitions {
            return true
        }
        // Otherwise check if user has purchased
        return storeService.hasCompetitionsAccess
    }

    private var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    private var filteredCompetitions: [Competition] {
        guard let userId = currentUserId else { return sortedCompetitions }

        let filtered: [Competition]
        switch filter {
        case .all:
            filtered = sortedCompetitions
        case .mine:
            filtered = sortedCompetitions.filter { $0.createdBy == userId }
        case .joined:
            filtered = sortedCompetitions.filter { $0.createdBy != userId }
        }
        return filtered
    }

    private var sortedCompetitions: [Competition] {
        competitions
            .filter { competition in
                // Hide hidden competitions (admin-hidden ceremonies)
                if competition.hidden == true {
                    return false
                }
                // Hide inactive competitions unless you're the owner
                if competition.status == .inactive {
                    return competition.createdBy == currentUserId
                }
                return true
            }
            .sorted { comp1, comp2 in
                // Inactive competitions always at the bottom
                if comp1.status == .inactive && comp2.status != .inactive { return false }
                if comp1.status != .inactive && comp2.status == .inactive { return true }
                // Then sort by creation date (newest first)
                return comp1.createdAt.dateValue() > comp2.createdAt.dateValue()
            }
    }

    /// The event type's document ID for a slug or ID; unknown values unchanged.
    private func canonicalEvent(_ event: String?) -> String? {
        guard let event else { return nil }
        return EventTypeCache.shared.eventTypes.first { $0.slug == event || $0.id == event }?.id ?? event
    }

    private func eventName(_ event: String?) -> String {
        guard event != nil else { return CompetitionAwardGrouping.unknownEventName }
        return EventTypeCache.shared.displayName(for: event)
    }

    /// Ceremonies as the grouping needs them: canonical event for matching, raw values for queries.
    private var awardCeremonies: [AwardCeremony] {
        ceremonies.compactMap { ceremony in
            guard let id = ceremony.id else { return nil }
            return AwardCeremony(
                id: id,
                event: canonicalEvent(ceremony.event),
                queryEvent: ceremony.event,
                year: ceremony.year,
                date: ceremony.date?.dateValue(),
                isHidden: ceremony.hidden == true,
                isComplete: ceremony.status == .complete || ceremony.status == .completed
            )
        }
    }

    private var awardChips: [AwardChip] {
        CompetitionAwardGrouping.chips(for: filteredCompetitions, event: { canonicalEvent($0.event) }, name: eventName)
    }

    private var activeAward: AwardFilter {
        CompetitionAwardGrouping.effectiveFilter(selectedAward, chips: awardChips)
    }

    private var activeAwardName: String? {
        if case .event(let event) = activeAward { return eventName(event) }
        return nil
    }

    private var awardSections: CeremonyYearSections<AwardGroup<Competition>> {
        let items = CompetitionAwardGrouping.filter(filteredCompetitions, by: activeAward, event: { canonicalEvent($0.event) })
        let groups = CompetitionAwardGrouping.groups(
            for: items,
            ceremonies: awardCeremonies,
            today: today,
            key: { AwardKey(event: canonicalEvent($0.event), year: $0.ceremonyYear) },
            name: eventName
        )
        return CompetitionAwardGrouping.sections(for: groups, today: today)
    }

    private func startCreate() {
        if canAccessCompetitions { showCreateCompetition = true } else { showPaywall = true }
    }

    private func startJoin() {
        if canAccessCompetitions { showJoinCompetition = true } else { showPaywall = true }
    }

    private func openCeremony(_ awardCeremony: AwardCeremony?) {
        guard let id = awardCeremony?.id, let ceremony = ceremonies.first(where: { $0.id == id }) else { return }
        selectedCeremony = ceremony
    }

    private var isShowingCeremony: Binding<Bool> {
        Binding(get: { selectedCeremony != nil }, set: { if !$0 { selectedCeremony = nil } })
    }

    private func toggleYear(_ year: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedYears.contains(year) { expandedYears.remove(year) } else { expandedYears.insert(year) }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Text("Competitions")
                        .font(.largeTitle)
                        .fontWeight(.bold)

                    Spacer()

                    Menu {
                        Button {
                            if canAccessCompetitions {
                                showCreateCompetition = true
                            } else {
                                showPaywall = true
                            }
                        } label: {
                            Label("Create Competition", systemImage: "plus.circle")
                        }

                        Button {
                            if canAccessCompetitions {
                                showJoinCompetition = true
                            } else {
                                showPaywall = true
                            }
                        } label: {
                            Label("Join Competition", systemImage: "person.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.title2)
                            .foregroundStyle(.blue)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)

                AppUpdateBanner()

                if !competitions.isEmpty {
                    Picker("Filter", selection: $filter) {
                        ForEach(CompetitionFilter.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                if !isLoading && !awardChips.isEmpty {
                    AwardChipsBar(chips: awardChips, selected: activeAward, onSelect: { selectedAward = $0 })
                }

                Group {
                    if isLoading {
                        Spacer()
                        ProgressView("Loading competitions...")
                        Spacer()
                    } else if competitions.isEmpty {
                        emptyState
                    } else if filteredCompetitions.isEmpty {
                        filteredEmptyState
                    } else {
                        competitionsList
                    }
                }
            }
            .background(CompetitionAwardColors.pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showCreateCompetition) {
                CreateCompetitionView()
            }
            .sheet(isPresented: $showJoinCompetition) {
                JoinCompetitionView()
            }
            .onChange(of: showCreateCompetition) { _, isShowing in
                if !isShowing {
                    refreshTrigger = UUID()
                }
            }
            .onChange(of: showJoinCompetition) { _, isShowing in
                if !isShowing {
                    refreshTrigger = UUID()
                }
            }
            .navigationDestination(item: $selectedCompetition) { competition in
                CompetitionDetailView(competition: competition)
            }
            .navigationDestination(item: $leaderboardCompetition) { competition in
                LeaderboardView(competition: competition)
            }
            .navigationDestination(isPresented: isShowingCeremony) {
                if let ceremony = selectedCeremony {
                    CeremonyDetailView(ceremony: ceremony)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .switchToCompetitionsTab)) { _ in
                // The ceremony's "your competitions" link: we are already on this tab, so go back to the list.
                selectedCeremony = nil
            }
            .sheet(item: $shareCompetition) { competition in
                InviteSheet(competition: competition)
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .task(id: refreshTrigger) {
                await loadCompetitions()
            }
            .task {
                await loadCeremonies()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { today = Date() }
            }
            .task {
                await AppUpdateService.shared.checkIfNeeded()
            }
            .onChange(of: router.pendingRoute, initial: true) {
                openRoutedCompetition()
            }
            .onChange(of: isLoading) {
                openRoutedCompetition()
            }
        }
    }

    /// Opens the competition from a tapped notification once the list has loaded.
    /// Clears the route either way, so a competition the user has left is not retried.
    private func openRoutedCompetition() {
        guard case .competition(let id) = router.pendingRoute, !isLoading else { return }
        router.pendingRoute = nil

        guard let competition = competitions.first(where: { $0.id == id }) else { return }
        leaderboardCompetition = nil
        selectedCompetition = competition
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Competitions", systemImage: "trophy")
        } description: {
            Text("Create a new competition or join one with an invite code")
        } actions: {
            VStack(spacing: 12) {
                Button {
                    if canAccessCompetitions {
                        showCreateCompetition = true
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Text("Create Competition")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    if canAccessCompetitions {
                        showJoinCompetition = true
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Text("Join Competition")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 40)
        }
    }

    private var filteredEmptyState: some View {
        ContentUnavailableView {
            Label(filter == .mine ? "No Competitions Created" : "No Competitions Joined", systemImage: "trophy")
        } description: {
            Text(filter == .mine
                 ? "You haven't created any competitions yet"
                 : "You haven't joined any competitions from others")
        } actions: {
            Button(filter == .mine ? "Create Competition" : "Join Competition") {
                if canAccessCompetitions {
                    if filter == .mine {
                        showCreateCompetition = true
                    } else {
                        showJoinCompetition = true
                    }
                } else {
                    showPaywall = true
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var competitionsList: some View {
        let sections = awardSections
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                CompetitionSectionLabel(text: "This season · \(String(sections.currentSeasonYear))")
                if sections.current.isEmpty {
                    CompetitionSeasonEmptyCard(
                        title: CompetitionAwardGrouping.emptySeasonTitle(year: sections.currentSeasonYear, filterName: activeAwardName),
                        message: CompetitionAwardGrouping.emptySeasonMessage,
                        onCreate: { startCreate() },
                        onJoin: { startJoin() }
                    )
                } else {
                    ForEach(sections.current, id: \.key) { group in
                        awardCard(group)
                    }
                }
                if !sections.previous.isEmpty {
                    CompetitionSectionLabel(text: "Previous seasons")
                        .padding(.top, 8)
                    ForEach(sections.previous, id: \.year) { yearGroup in
                        CompetitionYearRow(
                            year: yearGroup.year,
                            count: yearGroup.items.reduce(0) { $0 + $1.items.count },
                            isExpanded: expandedYears.contains(yearGroup.year),
                            onToggle: { toggleYear(yearGroup.year) }
                        )
                        if expandedYears.contains(yearGroup.year) {
                            ForEach(yearGroup.items, id: \.key) { group in
                                awardCard(group)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    private func awardCard(_ group: AwardGroup<Competition>) -> some View {
        AwardCardView(
            group: group,
            subtitle: CompetitionAwardGrouping.subtitle(for: group.ceremony, today: today),
            link: CompetitionAwardGrouping.link(
                for: group.ceremony,
                allInactive: group.items.allSatisfy { $0.status == .inactive },
                today: today
            ),
            eventColorHex: EventTypeCache.shared.color(for: group.key.event),
            currentUserId: currentUserId,
            onOpenCeremony: { openCeremony(group.ceremony) },
            onOpenCompetition: { selectedCompetition = $0 },
            onLeaderboard: { leaderboardCompetition = $0 },
            onInvite: { shareCompetition = $0 }
        )
    }

    private func loadCompetitions() async {
        isLoading = true
        error = nil

        do {
            for try await updatedCompetitions in FirestoreService.shared.myCompetitionsStream() {
                competitions = updatedCompetitions
                isLoading = false
            }
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    /// Ceremonies give each award card its date and its link to the ceremony.
    private func loadCeremonies() async {
        do {
            for try await updated in FirestoreService.shared.ceremoniesStream() {
                ceremonies = updated
            }
        } catch {
            // Keep the last list: the award cards still show, without dates or links.
        }
    }
}

struct InviteSheet: View {
    let competition: Competition
    @Environment(\.dismiss) private var dismiss
    @State private var showShareSheet = false

    private var inviteMessage: String {
        "Join my \(competition.eventDisplayName) competition!\n\nUse invite code: \(competition.inviteCode)\n\nDownload Awards With Friends:\nhttps://apps.apple.com/app/id1638720136"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 8) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 50))
                        .foregroundStyle(.blue)

                    Text("Invite Friends")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Share this competition with friends so they can join and compete!")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top)

                // Invite Code Card
                VStack(spacing: 8) {
                    Text("Invite Code")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(competition.inviteCode)
                        .font(.system(size: 32, weight: .bold, design: .monospaced))
                        .foregroundStyle(.primary)

                    Button {
                        UIPasteboard.general.string = competition.inviteCode
                    } label: {
                        Label("Copy Code", systemImage: "doc.on.doc")
                            .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)

                // Share Button
                ShareLink(item: inviteMessage) {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                        Text("Share Invite")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .cornerRadius(12)
                }

                Spacer()
            }
            .padding()
            .navigationTitle(competition.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview("Invite Sheet") {
    InviteSheet(competition: Competition.preview())
}

#Preview("Home View") {
    HomeView()
}

#Preview("With Competitions") {
    HomeViewPreview()
}

private struct HomeViewPreview: View {
    var body: some View {
        NavigationStack {
            List {
                // Filter picker
                Picker("Filter", selection: .constant(CompetitionFilter.all)) {
                    ForEach(CompetitionFilter.allCases, id: \.self) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)

                // Sample competitions
                ForEach(0..<3) { i in
                    CompetitionCard(
                        competition: Competition.preview(
                            name: ["Oscar Pool 2026", "Family Picks", "Movie Buffs"][i],
                            status: [.open, .open, .inactive][i]
                        ),
                        onLeaderboardTap: {}
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .navigationTitle("Competitions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Image(systemName: "plus")
                }
            }
        }
    }
}
