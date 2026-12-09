import SwiftUI

/// Wraps the app's root content with the minimum-version gate:
/// - `.forced`: a full-screen, non-dismissible "Update required" screen covers everything (including
///   login) and the content underneath is disabled.
/// - `.optional`: a dismissible "Update available" alert, shown at most once per launch per
///   `minimumVersion`.
struct AppVersionGateView<Content: View>: View {
    let gate: AppVersionGate
    @ViewBuilder var content: () -> Content

    @Environment(\.openURL) private var openURL

    private var isForced: Bool {
        gate.state.isForced
    }

    private var optionalUpdate: (minimum: String, storeUrl: String)? {
        if case .optional(let minimum, let storeUrl) = gate.state {
            return (minimum, storeUrl)
        }
        return nil
    }

    /// True while an optional update is pending and the user hasn't dismissed it for this minimum.
    private var isOptionalAlertPresented: Binding<Bool> {
        Binding(
            get: {
                guard let optionalUpdate else { return false }
                return gate.dismissedMinimum != optionalUpdate.minimum
            },
            set: { isPresented in
                // Any dismissal (Update or Later) counts as "shown once for this minimum".
                if !isPresented, let optionalUpdate {
                    gate.dismissedMinimum = optionalUpdate.minimum
                }
            }
        )
    }

    var body: some View {
        ZStack {
            content()
                .disabled(isForced)
                .accessibilityHidden(isForced)

            if case .forced(let minimum, let storeUrl) = gate.state {
                ForcedUpdateScreen(minimumVersion: minimum, storeUrl: storeUrl)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isForced)
        // The ZStack layer above only covers this view hierarchy. Anything presented from inside the
        // content (a sheet, an alert, the keyboard) sits in its own UIKit layer above it, so the forced
        // screen is also hosted in a dedicated window above everything else.
        .onChange(of: gate.state, initial: true) { _, newState in
            if case .forced(let minimum, let storeUrl) = newState {
                ForcedUpdateWindow.shared.show(minimumVersion: minimum, storeUrl: storeUrl)
            } else {
                ForcedUpdateWindow.shared.hide()
            }
        }
        .alert("Update available", isPresented: isOptionalAlertPresented) {
            Button("Update") {
                if let optionalUpdate {
                    open(optionalUpdate.storeUrl)
                }
            }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Version \(optionalUpdate?.minimum ?? "") or newer of Awards With Friends is available. Update now for the latest features and fixes.")
        }
    }

    private func open(_ storeUrl: String) {
        if let url = URL(string: storeUrl) {
            openURL(url)
        }
    }
}

/// Blocking screen shown when the admin has ticked "Force update" and this build is below the minimum.
struct ForcedUpdateScreen: View {
    let minimumVersion: String
    let storeUrl: String

    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.blue)
                    .accessibilityHidden(true)

                VStack(spacing: 12) {
                    Text("Update required")
                        .font(.title)
                        .fontWeight(.bold)

                    Text("This version of Awards With Friends is no longer supported. Please update to version \(minimumVersion) or newer to continue.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()

                Button {
                    if let url = URL(string: storeUrl) {
                        openURL(url)
                    }
                } label: {
                    Text("Update now")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
            .padding()
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// Hosts `ForcedUpdateScreen` in its own `UIWindow` above the app's window (and above presented
/// sheets, alerts and the keyboard), so a forced update covers the whole app regardless of what the
/// user had open when the admin ticked "Force update".
@MainActor
final class ForcedUpdateWindow {
    static let shared = ForcedUpdateWindow()

    private var window: UIWindow?

    private init() {}

    var isShowing: Bool { window != nil }

    func show(minimumVersion: String, storeUrl: String) {
        let screen = ForcedUpdateScreen(minimumVersion: minimumVersion, storeUrl: storeUrl)

        if let host = window?.rootViewController as? UIHostingController<ForcedUpdateScreen> {
            host.rootView = screen
            return
        }

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return
        }

        // Dismiss any keyboard belonging to the content underneath; the keyboard window sits above
        // every app window, including this one.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)

        let overlay = UIWindow(windowScene: scene)
        overlay.windowLevel = .alert + 1
        overlay.backgroundColor = .clear
        overlay.rootViewController = UIHostingController(rootView: screen)
        overlay.isHidden = false
        window = overlay
    }

    func hide() {
        window?.isHidden = true
        window = nil
    }
}

#Preview("Forced update") {
    ForcedUpdateScreen(minimumVersion: "1.4.0", storeUrl: AppVersionGate.fallbackStoreUrl)
}
