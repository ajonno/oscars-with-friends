import Foundation

/// Decides whether a category is a ceremony's top film award ("Best Picture" or its equivalent).
nonisolated enum BestPictureCategory {
    /// Category names that count as the top film award, matched after `normalized(_:)`.
    static let names: [String] = [
        "Best Picture",
        "Best Motion Picture – Drama",
        "Best Motion Picture – Musical or Comedy",
        "Best Film",
    ]

    /// The normalised form of each entry in `names`, built once for membership checks.
    private static let normalizedNames: Set<String> = Set(names.map { normalized($0) })

    /// True when `categoryName` is one of `names`, ignoring case, extra whitespace and the kind of dash.
    static func matches(categoryName: String) -> Bool {
        normalizedNames.contains(normalized(categoryName))
    }

    /// The comparison form of a name: dashes unified, spaced and lowercased.
    static func normalized(_ name: String) -> String {
        // Step 1: each dash character becomes an ASCII hyphen.
        var unified = ""
        for scalar in name.unicodeScalars {
            switch scalar.value {
            case 0x2010, // HYPHEN
                 0x2011, // NON-BREAKING HYPHEN
                 0x2012, // FIGURE DASH
                 0x2013, // EN DASH
                 0x2014, // EM DASH
                 0x2015, // HORIZONTAL BAR
                 0x2212: // MINUS SIGN
                unified += "-"
            default:
                unified.unicodeScalars.append(scalar)
            }
        }
        // Step 2: every hyphen gets a space on each side.
        let spaced = unified.replacingOccurrences(of: "-", with: " - ")
        // Step 3: split on whitespace and newlines, drop empty pieces, join with a single space.
        let words = spaced.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        // Step 4: lowercase.
        return words.joined(separator: " ").lowercased()
    }
}
