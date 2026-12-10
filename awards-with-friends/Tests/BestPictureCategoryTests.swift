import XCTest
@testable import awards_with_friends

final class BestPictureCategoryTests: XCTestCase {

    // MARK: - Names list

    func testNamesList() {
        XCTAssertEqual(
            BestPictureCategory.names,
            [
                "Best Picture",
                "Best Motion Picture \u{2013} Drama",
                "Best Motion Picture \u{2013} Musical or Comedy",
                "Best Film",
            ]
        )
    }

    // MARK: - Matches the real DEV category names

    func testMatchesExactDevNames() {
        let names = [
            // Oscars and Critics Choice
            "Best Picture",
            // Golden Globes
            "Best Motion Picture \u{2013} Drama",
            "Best Motion Picture \u{2013} Musical or Comedy",
            // BAFTA
            "Best Film",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Ignores case and whitespace

    func testMatchesIgnoringCaseAndWhitespace() {
        let names = [
            "best picture",
            "BEST PICTURE",
            "  Best   Picture \n",
            "Best\u{00A0}Picture",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Accepts any dash style

    func testMatchesAnyDashStyle() {
        let names = [
            "Best Motion Picture - Drama",
            "Best Motion Picture \u{2014} Drama",
            "Best Motion Picture\u{2013}Drama",
            "Best Motion Picture -Musical or Comedy",
        ]
        for name in names {
            XCTAssertTrue(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Does not match other film categories

    func testDoesNotMatchOtherFilmCategories() {
        let names = [
            "Best Motion Picture \u{2013} Animated",
            "Best Motion Picture \u{2013} Non-English Language",
            "Best Director \u{2013} Motion Picture",
            "Best Female Actor in a Motion Picture \u{2013} Drama",
            "Outstanding British Film",
            "Film Not in the English Language",
            "Animated Film",
            "British Short Film",
            "Best Short Film",
            "Best Animated Feature",
            "Best Foreign Language Film",
            "Animated Feature Film",
            "International Feature Film",
            "Outstanding Producer of Theatrical Motion Pictures",
            "Outstanding Performance by a Cast in a Motion Picture",
            "Best Actor",
            "Directing",
        ]
        for name in names {
            XCTAssertFalse(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Does not match partial or empty names

    func testDoesNotMatchPartialOrEmpty() {
        let names = [
            "",
            "Best",
            "Picture",
            "Best Pictures",
            "The Best Picture",
            "Best Picture Award",
        ]
        for name in names {
            XCTAssertFalse(BestPictureCategory.matches(categoryName: name), "name: \(name)")
        }
    }

    // MARK: - Normalized form

    func testNormalizedExamples() {
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture \u{2013} Drama"),
            "best motion picture - drama"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("  BEST   picture\n"),
            "best picture"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture\u{2014}Drama"),
            "best motion picture - drama"
        )
        XCTAssertEqual(
            BestPictureCategory.normalized("Best Motion Picture - Non-English Language"),
            "best motion picture - non - english language"
        )
        XCTAssertEqual(BestPictureCategory.normalized(""), "")
    }
}
