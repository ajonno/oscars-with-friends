import XCTest
@testable import awards_with_friends

final class AppVersionComparisonTests: XCTestCase {

    // MARK: - Equal versions

    func testEqualVersionsWithDifferentLengthsAreNotOlder() {
        XCTAssertFalse(AppVersionComparison.isOlder("1.4", than: "1.4.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.4.0", than: "1.4"))
        XCTAssertFalse(AppVersionComparison.isOlder("2", than: "2.0.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.4.0", than: "1.4.0"))
    }

    // MARK: - Current is older

    func testHigherMinorIsOlder() {
        XCTAssertTrue(AppVersionComparison.isOlder("1.3.9", than: "1.4.0"))
        XCTAssertTrue(AppVersionComparison.isOlder("1.3", than: "1.4"))
    }

    func testHigherPatchIsOlder() {
        XCTAssertTrue(AppVersionComparison.isOlder("1.4.0", than: "1.4.1"))
        XCTAssertTrue(AppVersionComparison.isOlder("1.4", than: "1.4.1"))
    }

    func testHigherMajorIsOlder() {
        XCTAssertTrue(AppVersionComparison.isOlder("1.9.9", than: "2.0.0"))
    }

    func testTwoDigitPartsCompareNumericallyNotLexically() {
        XCTAssertFalse(AppVersionComparison.isOlder("1.10.0", than: "1.9.3"))
        XCTAssertTrue(AppVersionComparison.isOlder("1.9.3", than: "1.10.0"))
        XCTAssertTrue(AppVersionComparison.isOlder("1.2.9", than: "1.2.10"))
    }

    // MARK: - Current is newer

    func testNewerCurrentIsNotOlder() {
        XCTAssertFalse(AppVersionComparison.isOlder("1.5.0", than: "1.4.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.4.1", than: "1.4"))
        XCTAssertFalse(AppVersionComparison.isOlder("2.0", than: "1.99.99"))
    }

    // MARK: - Bad data never locks users out

    func testUnparsableInputReturnsFalse() {
        XCTAssertFalse(AppVersionComparison.isOlder("1.4.beta", than: "1.5.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.0.0", than: "1.5.0-rc1"))
        XCTAssertFalse(AppVersionComparison.isOlder("", than: "1.5.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.0.0", than: ""))
        XCTAssertFalse(AppVersionComparison.isOlder("abc", than: "def"))
        XCTAssertFalse(AppVersionComparison.isOlder("1..0", than: "1.5.0"))
        XCTAssertFalse(AppVersionComparison.isOlder("1.0.0", than: "-1.0.0"))
    }

    func testPartsParsing() {
        XCTAssertEqual(AppVersionComparison.parts("1.10.0"), [1, 10, 0])
        XCTAssertEqual(AppVersionComparison.parts(" 1.4 "), [1, 4])
        XCTAssertNil(AppVersionComparison.parts(""))
        XCTAssertNil(AppVersionComparison.parts("1.x"))
    }
}

final class AppVersionGateStateTests: XCTestCase {

    private func document(minimum: String?, force: Bool? = nil, storeUrl: String? = nil) -> [String: Any] {
        var ios: [String: Any] = [:]
        if let minimum { ios["minimumVersion"] = minimum }
        if let force { ios["forceUpdate"] = force }
        if let storeUrl { ios["storeUrl"] = storeUrl }
        return ["ios": ios, "android": [String: Any](), "updatedBy": "test"]
    }

    func testMissingDocumentIsUpToDate() {
        XCTAssertEqual(AppVersionGate.resolveState(from: nil, currentVersion: "1.0.0"), .upToDate)
    }

    func testMissingIosMapIsUpToDate() {
        let data: [String: Any] = ["android": ["minimumVersion": "9.9.9", "forceUpdate": true]]
        XCTAssertEqual(AppVersionGate.resolveState(from: data, currentVersion: "1.0.0"), .upToDate)
    }

    func testEmptyMinimumIsUpToDate() {
        XCTAssertEqual(
            AppVersionGate.resolveState(from: document(minimum: "", force: true), currentVersion: "1.0.0"),
            .upToDate
        )
        XCTAssertEqual(
            AppVersionGate.resolveState(from: document(minimum: "   ", force: true), currentVersion: "1.0.0"),
            .upToDate
        )
    }

    func testCurrentAtOrAboveMinimumIsUpToDate() {
        XCTAssertEqual(
            AppVersionGate.resolveState(from: document(minimum: "1.2.0", force: true), currentVersion: "1.2.0"),
            .upToDate
        )
        XCTAssertEqual(
            AppVersionGate.resolveState(from: document(minimum: "1.2.0", force: true), currentVersion: "1.3"),
            .upToDate
        )
    }

    func testBelowMinimumWithoutForceIsOptionalAndUsesFallbackStoreUrl() {
        let state = AppVersionGate.resolveState(from: document(minimum: "1.4.0", force: false, storeUrl: ""), currentVersion: "1.2.0")
        XCTAssertEqual(state, .optional(minimum: "1.4.0", storeUrl: AppVersionGate.fallbackStoreUrl))
    }

    func testMissingForceFlagDefaultsToOptional() {
        let state = AppVersionGate.resolveState(from: document(minimum: "1.4.0"), currentVersion: "1.2.0")
        XCTAssertEqual(state, .optional(minimum: "1.4.0", storeUrl: AppVersionGate.fallbackStoreUrl))
    }

    func testBelowMinimumWithForceIsForcedAndUsesConfiguredStoreUrl() {
        let state = AppVersionGate.resolveState(
            from: document(minimum: "1.4.0", force: true, storeUrl: "https://apps.apple.com/app/id123"),
            currentVersion: "1.2.0"
        )
        XCTAssertEqual(state, .forced(minimum: "1.4.0", storeUrl: "https://apps.apple.com/app/id123"))
        XCTAssertTrue(state.isForced)
    }

    func testUnparsableMinimumNeverBlocks() {
        let state = AppVersionGate.resolveState(from: document(minimum: "latest", force: true), currentVersion: "1.2.0")
        XCTAssertEqual(state, .upToDate)
    }
}
