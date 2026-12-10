import Foundation

/// Picks the URL the app loads for a nominee photo.
nonisolated enum NomineeImageURL {
    /// TMDB size segments narrower than this width are upgraded to it.
    static let tmdbMinimumWidth = 500

    /// Returns the URL to load for a nominee photo: a TMDB `w<N>` URL with N below 500 gets `w500`; every other URL is returned unchanged.
    static func displayURL(for url: URL) -> URL {
        guard url.host?.lowercased() == "image.tmdb.org" else {
            return url
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        let pieces = components.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        guard pieces.count >= 5,
              pieces[0] == "",
              pieces[1] == "t",
              pieces[2] == "p" else {
            return url
        }
        let segment = pieces[3]
        let digits = segment.dropFirst()
        guard segment.count >= 2,
              segment.first == "w",
              digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let width = Int(digits),
              width < tmdbMinimumWidth else {
            return url
        }
        var upgraded = pieces.map { String($0) }
        upgraded[3] = "w\(tmdbMinimumWidth)"
        components.percentEncodedPath = upgraded.joined(separator: "/")
        return components.url ?? url
    }
}
