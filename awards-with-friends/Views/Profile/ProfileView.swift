import SwiftUI
import UIKit
import FirebaseAuth
import Kingfisher

struct ProfileView: View {
    @Environment(AuthService.self) private var authService
    @State private var showSignOutConfirmation = false
    @State private var showDeleteAccountConfirmation = false
    @State private var showDeleteAccountFinalConfirmation = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var notificationRow: NotificationRowState?
    @State private var isRequestingNotifications = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    private var user: FirebaseAuth.User? {
        Auth.auth().currentUser
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("Profile")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 8)

                List {
                    // User Info Section
                    Section {
                    HStack(spacing: 16) {
                        // Avatar
                        if let photoURL = user?.photoURL {
                            KFImage(photoURL)
                                .placeholder {
                                    Image(systemName: "person.circle.fill")
                                        .resizable()
                                        .foregroundStyle(.gray)
                                }
                                .fade(duration: 0.25)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 60, height: 60)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: "person.circle.fill")
                                .resizable()
                                .frame(width: 60, height: 60)
                                .foregroundStyle(.gray)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(user?.displayName ?? "User")
                                .font(.headline)

                            Text(user?.email ?? "")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }

                // Account Section
                Section("Account") {
                    if let providerId = user?.providerData.first?.providerID {
                        HStack {
                            Text("Sign-in Method")
                            Spacer()
                            Text(providerDisplayName(providerId))
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let creationDate = user?.metadata.creationDate {
                        HStack {
                            Text("Member Since")
                            Spacer()
                            Text(creationDate, style: .date)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // App Info Section
                Section("App") {
                    if let notificationRow {
                        Button {
                            handleNotificationRowTap(notificationRow)
                        } label: {
                            notificationRowLabel(notificationRow)
                        }
                        // Without this the List tints the whole label blue; only the
                        // "Turn on notifications" call to action should use the accent colour.
                        .foregroundStyle(.primary)
                        .disabled(isRequestingNotifications)
                        .accessibilityIdentifier("profile.notifications")
                    }

                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.appVersion)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("Build")
                        Spacer()
                        Text(Bundle.main.buildNumber)
                            .foregroundStyle(.secondary)
                    }
                }

                // Sign Out Section
                Section {
                    Button(role: .destructive) {
                        showSignOutConfirmation = true
                    } label: {
                        if authService.isSigningOut {
                            HStack {
                                ProgressView()
                                    .padding(.trailing, 8)
                                Text("Signing Out…")
                            }
                        } else {
                            Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    .disabled(authService.isSigningOut)
                }

                // Delete Account Section
                Section {
                    Button(role: .destructive) {
                        showDeleteAccountConfirmation = true
                    } label: {
                        if isDeletingAccount {
                            HStack {
                                ProgressView()
                                    .padding(.trailing, 8)
                                Text("Deleting Account...")
                            }
                        } else {
                            Label("Delete Account", systemImage: "trash")
                        }
                    }
                    .disabled(isDeletingAccount || authService.isSigningOut)
                } footer: {
                    Text("This will permanently delete your account and all associated data.")
                }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task { await refreshNotificationRow() }
            .onChange(of: scenePhase) { _, phase in
                // The user may have changed the setting in the Settings app.
                if phase == .active {
                    Task { await refreshNotificationRow() }
                }
            }
            .confirmationDialog(
                "Sign Out",
                isPresented: $showSignOutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Sign Out", role: .destructive) {
                    // The coordinator sets isSigningOut before its first await, so the progress state and
                    // the blocking overlay appear as the dialog closes, and a second tap is ignored.
                    Task {
                        await authService.signOut()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Are you sure you want to sign out?")
            }
            .confirmationDialog(
                "Delete Account",
                isPresented: $showDeleteAccountConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Account", role: .destructive) {
                    showDeleteAccountFinalConfirmation = true
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Are you sure you want to delete your account? This action cannot be undone.")
            }
            .confirmationDialog(
                "Final Confirmation",
                isPresented: $showDeleteAccountFinalConfirmation,
                titleVisibility: .visible
            ) {
                Button("Yes, Delete My Account", role: .destructive) {
                    deleteAccount()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will permanently delete all your data including competitions you've joined and votes you've cast. Are you absolutely sure?")
            }
            .alert("Couldn't Sign Out", isPresented: .init(
                get: { authService.signOutCoordinator.errorMessage != nil },
                set: { if !$0 { authService.signOutCoordinator.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(authService.signOutCoordinator.errorMessage ?? "An error occurred")
            }
            .alert("Error", isPresented: .init(
                get: { deleteAccountError != nil },
                set: { if !$0 { deleteAccountError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteAccountError ?? "An error occurred")
            }
        }
    }

    private func deleteAccount() {
        isDeletingAccount = true
        deleteAccountError = nil

        Task {
            do {
                try await authService.deleteAccount()
            } catch {
                await MainActor.run {
                    deleteAccountError = error.localizedDescription
                    isDeletingAccount = false
                }
            }
        }
    }

    // MARK: - Notifications row

    private func notificationRowLabel(_ state: NotificationRowState) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.title)
                    .foregroundStyle(state == .notAsked ? Color.accentColor : Color.primary)
                if let hint = state.hint {
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if isRequestingNotifications {
                ProgressView()
            } else if let value = state.value {
                Text(value)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private func refreshNotificationRow() async {
        let status = await NotificationService.shared.authorizationStatus()
        notificationRow = NotificationRowState(status: status)
    }

    private func handleNotificationRowTap(_ state: NotificationRowState) {
        switch state.action {
        case .requestPermission:
            // Explicit request: bypasses the branded prompt's snooze and dismissal limit. As with the
            // prompt, the system remembers the answer, so nothing else is stored.
            guard !isRequestingNotifications else { return }
            isRequestingNotifications = true
            Task {
                _ = await NotificationService.shared.requestPermission()
                isRequestingNotifications = false
                await refreshNotificationRow()
            }
        case .openSettings:
            // The deployment target is iOS 18.6, so the notification-settings URL (iOS 16+) is always
            // available; no fallback to openSettingsURLString is needed.
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                openURL(url)
            }
        }
    }

    private func providerDisplayName(_ providerId: String) -> String {
        switch providerId {
        case "apple.com":
            return "Apple"
        case "google.com":
            return "Google"
        case "password":
            return "Email"
        default:
            return providerId
        }
    }
}

extension Bundle {
    var appVersion: String {
        object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var buildNumber: String {
        object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}

#Preview {
    ProfileView()
        .environment(AuthService())
}
