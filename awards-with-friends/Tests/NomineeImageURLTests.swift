import XCTest
@testable import awards_with_friends

final class NomineeImageURLTests: XCTestCase {

    // MARK: - Helpers

    private func display(_ string: String) -> String {
        NomineeImageURL.displayURL(for: URL(string: string)!).absoluteString
    }

    // MARK: - Upgrades small TMDB widths to w500

    func testUpgradesW200Poster() {
        XCTAssertEqual(
            display("https://image.tmdb.org/t/p/w200/abc123.jpg"),
            "https://image.tmdb.org/t/p/w500/abc123.jpg"
        )
    }

    func testUpgradesSmallerSizes() {
        for size in ["w92", "w185", "w342", "w499", "w0"] {
            let input = "https://image.tmdb.org/t/p/\(size)/abc.jpg"
            XCTAssertEqual(
                display(input),
                "https://image.tmdb.org/t/p/w500/abc.jpg",
                "input: \(input)"
            )
        }
    }

    // MARK: - Keeps widths at or above the minimum

    func testKeepsW500AndLarger() {
        for size in ["w500", "w780", "w1280"] {
            let input = "https://image.tmdb.org/t/p/\(size)/abc.jpg"
            XCTAssertEqual(display(input), input, "input: \(input)")
        }
    }

    // MARK: - Keeps segments that are not a width

    func testKeepsNonWidthSegments() {
        for size in ["h632", "original", "w", "wabc", "W200", "w20a"] {
            let input = "https://image.tmdb.org/t/p/\(size)/abc.jpg"
            XCTAssertEqual(display(input), input, "input: \(input)")
        }
    }

    // MARK: - Keeps other hosts unchanged

    func testKeepsOtherHosts() {
        let placeholder = "https://awardswithfriends-25718.web.app/placeholders/person.svg"
        XCTAssertEqual(display(placeholder), placeholder)

        let example = "https://example.com/t/p/w200/abc.jpg"
        XCTAssertEqual(display(example), example)
    }

    // MARK: - Host matching

    func testHostIsCaseInsensitive() {
        let url = URL(string: "https://IMAGE.TMDB.ORG/t/p/w200/abc.jpg")!
        XCTAssertEqual(NomineeImageURL.displayURL(for: url).path, "/t/p/w500/abc.jpg")
    }

    // MARK: - Paths that do not match the TMDB layout

    func testKeepsShortOrOtherPaths() {
        for input in [
            "https://image.tmdb.org/t/p/w200",
            "https://image.tmdb.org/x/p/w200/abc.jpg",
            "https://image.tmdb.org/",
        ] {
            XCTAssertEqual(display(input), input, "input: \(input)")
        }
    }

    // MARK: - Rest of the URL is preserved

    func testKeepsQueryAndFragment() {
        XCTAssertEqual(
            display("https://image.tmdb.org/t/p/w200/abc.jpg?x=1#frag"),
            "https://image.tmdb.org/t/p/w500/abc.jpg?x=1#frag"
        )
    }

    func testKeepsPercentEncoding() {
        XCTAssertEqual(
            display("https://image.tmdb.org/t/p/w200/a%20b.jpg"),
            "https://image.tmdb.org/t/p/w500/a%20b.jpg"
        )
    }

    func testHttpSchemeAlsoUpgraded() {
        XCTAssertEqual(
            display("http://image.tmdb.org/t/p/w200/abc.jpg"),
            "http://image.tmdb.org/t/p/w500/abc.jpg"
        )
    }

    // MARK: - Constant

    func testMinimumWidthConstant() {
        XCTAssertEqual(NomineeImageURL.tmdbMinimumWidth, 500)
    }
}
