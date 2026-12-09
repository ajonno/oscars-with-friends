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
    @State private var selectedTab: AppTab = .ceremonies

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
            try? await Task.sleep(for: .seconds(1))
            await NotificationService.shared.requestPermissionIfNeeded()
            // This view appears on every sign-in, so the token always reaches the new account.
            await NotificationService.shared.syncTokenWithServer()
        }
    }
}

#Preview("Logged In") {
    ContentView()
        .environment(AuthService())
}

#Preview("Logged Out") {
    ContentView()
        .environment(AuthService())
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
