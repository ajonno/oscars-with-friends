import SwiftUI

struct ContentView: View {
    @Environment(AuthService.self) private var authService

    var body: some View {
        Group {
            if authService.isLoading {
                // Loading state while checking auth
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.5)

                    Text("Loading...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemBackground))
            } else if authService.user != nil {
                // Authenticated - show main app
                MainTabView()
            } else {
                // Not authenticated - show login
                LoginView()
            }
        }
        .animation(.easeInOut, value: authService.user != nil)
        .devEnvironmentBanner()
    }
}

enum AppTab: Int {
    case ceremonies
    case competitions
    case profile
}

struct MainTabView: View {
    @Environment(AppVersionGate.self) private var versionGate
    @State private var selectedTab: AppTab = .ceremonies
    @State private var notificationPrompt = NotificationPromptCoordinator()

    /// The notification screen waits until the version gate has heard from Firestore and no update
    /// prompt (forced screen or optional alert) is showing, so the two never compete.
    private var canPresentNotificationPrompt: Bool {
        notificationPrompt.isEligible && versionGate.hasResolved && !versionGate.isPromptingForUpdate
    }

    private var router: NotificationRouter { NotificationRouter.shared }

    var body: some View {
        TabView(selection: $selectedTab) {
            CeremoniesListView()
                .tabItem {
                    Label("Ceremonies", systemImage: "trophy.fill")
                }
                .tag(AppTab.ceremonies)

            HomeView()
                .tabItem {
                    Label("Competitions", systemImage: "person.3.fill")
                }
                .tag(AppTab.competitions)

            ProfileView()
                .tabItem {
                    Label("Profile", systemImage: "person.circle")
                }
                .tag(AppTab.profile)
        }
        .onReceive(NotificationCenter.default.publisher(for: .switchToCompetitionsTab)) { _ in
            selectedTab = .competitions
        }
        .onChange(of: router.pendingRoute, initial: true) { _, route in
            // A tapped notification: show the tab that holds it. That tab's view opens it.
            switch route {
            case .competition:
                selectedTab = .competitions
            case .ceremony:
                selectedTab = .ceremonies
            case nil:
                break
            }
        }
        .task {
            // Let the tab view settle after sign-in before deciding; MainTabView only exists when signed in,
            // so the screen never appears over login.
            try? await Task.sleep(for: .seconds(1))
            // Re-registers with APNs when permission is already granted (keeps the FCM token fresh);
            // otherwise only decides whether the branded prompt is eligible.
            await notificationPrompt.evaluate()
            // This view appears on every sign-in, so the token always reaches the new account.
            await NotificationService.shared.syncTokenWithServer()
        }
        .onChange(of: canPresentNotificationPrompt, initial: true) { _, canPresent in
            if canPresent {
                notificationPrompt.presentIfEligible()
            }
        }
        .sheet(isPresented: $notificationPrompt.isPresented) {
            NotificationPromptView(
                isRequesting: notificationPrompt.isRequesting,
                onTurnOn: { Task { await notificationPrompt.turnOn() } },
                onNotNow: { notificationPrompt.notNow() }
            )
            // Only the two buttons record a choice.
            .interactiveDismissDisabled()
        }
    }
}

#Preview("Logged In") {
    ContentView()
        .environment(AuthService())
        .environment(AppVersionGate())
}

#Preview("Logged Out") {
    ContentView()
        .environment(AuthService())
        .environment(AppVersionGate())
}

private extension View {
    @ViewBuilder
    func devEnvironmentBanner() -> some View {
        #if FIREBASE_DEV
        self.safeAreaInset(edge: .top) {
            Text("DEV FIREBASE")
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.orange.gradient)
        }
        #else
        self
        #endif
    }
}
