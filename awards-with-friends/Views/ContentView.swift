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
        .devEnvironmentTint()
    }
}

enum AppTab: Int {
    case ceremonies
    case competitions
    case profile
}

struct MainTabView: View {
    @Environment(AppVersionGate.self) private var versionGate
    @Environment(AuthService.self) private var authService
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
        .overlay {
            // Sign-out can take a few seconds (it detaches the push token first). Cover the tabs, tab bar
            // included, so nothing can be done on the old account meanwhile.
            if authService.isSigningOut {
                SigningOutOverlay()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: authService.isSigningOut)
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

/// Blocks the signed-in screens while a sign-out runs.
struct SigningOutOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                Text("Signing out…")
                    .font(.headline)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        // Swallow every touch, so the tabs underneath can't be used.
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Signing out")
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("signingOutOverlay")
    }
}

#Preview("Signing Out") {
    SigningOutOverlay()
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
    /// Dev builds tint the status bar orange. The tint sits only behind the status bar, which
    /// never holds app controls, and takes no part in layout or touches, so it can't cover anything.
    @ViewBuilder
    func devEnvironmentTint() -> some View {
        #if FIREBASE_DEV
        self.overlay {
            // Respects the safe area, so it starts below the status bar and reports the status
            // bar's height as its top inset. The colour is shifted up into the status bar.
            GeometryReader { proxy in
                Color.orange
                    .frame(maxWidth: .infinity)
                    .frame(height: proxy.safeAreaInsets.top)
                    .offset(y: -proxy.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        #else
        self
        #endif
    }
}
