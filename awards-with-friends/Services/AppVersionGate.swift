import Foundation
import FirebaseFirestore
import Observation

/// Result of comparing the running app against the minimum version published by the web admin
/// (Settings → Minimum App Version), stored in Firestore at `config/appVersions`.
nonisolated enum UpdateState: Equatable {
    case upToDate
    case optional(minimum: String, storeUrl: String)
    case forced(minimum: String, storeUrl: String)

    var isForced: Bool {
        if case .forced = self { return true }
        return false
    }
}

/// Pure version-string comparison. Kept free of Firebase and UI so it can be unit tested.
///
/// Rules:
/// - Split both strings on `.`, parse each part as an `Int`, right-pad the shorter list with zeros,
///   then compare part by part. `1.4 == 1.4.0`; `1.10.0 > 1.9.3`.
/// - If either side fails to parse, the caller is treated as up to date (`false`) so bad data never
///   locks users out.
nonisolated enum AppVersionComparison {
    static func isOlder(_ current: String, than minimum: String) -> Bool {
        guard var a = parts(current), var b = parts(minimum) else { return false }
        let count = max(a.count, b.count)
        a += Array(repeating: 0, count: count - a.count)
        b += Array(repeating: 0, count: count - b.count)
        for (x, y) in zip(a, b) where x != y {
            return x < y
        }
        return false
    }

    /// Returns the numeric components of a dotted version string, or `nil` if any component is not a
    /// non-negative integer (or the string is empty).
    static func parts(_ version: String) -> [Int]? {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var result: [Int] = []
        for piece in trimmed.split(separator: ".", omittingEmptySubsequences: false) {
            guard let value = Int(piece), value >= 0 else { return nil }
            result.append(value)
        }
        return result
    }
}

/// Listens to `config/appVersions` for the app's lifetime and exposes whether the running build must
/// (or may) be updated. Attach it above navigation and auth so a forced update also covers the login
/// screen; the document is readable without authentication.
@Observable
final class AppVersionGate {
    /// App Store listing used when the admin has not set a store URL.
    nonisolated static let fallbackStoreUrl = "https://apps.apple.com/app/id1638720136"

    /// Firestore path of the document written by the web admin.
    static let documentPath = "config/appVersions"

    private(set) var state: UpdateState = .upToDate

    /// False until the listener has called back once (snapshot or error). Other prompts (the
    /// notification pre-permission sheet) wait for this so they don't race an update prompt in.
    private(set) var hasResolved = false

    /// `minimumVersion` for which the user tapped "Later" (or otherwise dismissed the optional alert)
    /// during this launch. The optional alert is shown at most once per launch per minimum value.
    var dismissedMinimum: String?

    /// True while an update UI is on screen: the forced screen, or an optional alert not yet dismissed
    /// for this minimum. Other modal prompts hold off while this is true.
    var isPromptingForUpdate: Bool {
        switch state {
        case .upToDate:
            return false
        case .forced:
            return true
        case .optional(let minimum, _):
            return dismissedMinimum != minimum
        }
    }

    /// Marketing version (`CFBundleShortVersionString`). The build number is deliberately ignored.
    let currentVersion: String

    private var listener: ListenerRegistration?

    init(currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") {
        self.currentVersion = currentVersion
    }

    deinit {
        listener?.remove()
    }

    /// Starts the snapshot listener. Safe to call more than once; only the first call attaches.
    func start() {
        guard listener == nil else { return }

        listener = Firestore.firestore().document(Self.documentPath)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                if !self.hasResolved {
                    self.hasResolved = true
                }

                // Listener error or offline: keep the last known state rather than unblocking or
                // blocking on incomplete information. Firestore keeps retrying on its own.
                if let error {
                    print("AppVersionGate: listener error, keeping last state: \(error)")
                    return
                }

                let newState = Self.resolveState(from: snapshot?.data(), currentVersion: self.currentVersion)
                if newState != self.state {
                    self.state = newState
                }
            }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    /// Derives the update state from the raw `config/appVersions` document.
    ///
    /// Missing document, missing `ios` map or empty `minimumVersion` all mean "no prompt".
    nonisolated static func resolveState(from data: [String: Any]?, currentVersion: String) -> UpdateState {
        guard let data,
              let ios = data["ios"] as? [String: Any],
              let minimum = (ios["minimumVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !minimum.isEmpty
        else {
            return .upToDate
        }

        guard AppVersionComparison.isOlder(currentVersion, than: minimum) else {
            return .upToDate
        }

        let force = ios["forceUpdate"] as? Bool ?? false
        let configuredUrl = (ios["storeUrl"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let storeUrl = configuredUrl.isEmpty ? fallbackStoreUrl : configuredUrl

        return force
            ? .forced(minimum: minimum, storeUrl: storeUrl)
            : .optional(minimum: minimum, storeUrl: storeUrl)
    }
}
