import XCTest

/// «Нет связи с …» put away by hand (Phone/HiddenLost.swift, compiled in
/// here): what stays away, and what comes back. Nothing is launched or tapped.
final class HiddenLostTests: XCTestCase {
    private let suite = "me.lovearound.hidden-lost-tests"
    private var defaults: UserDefaults!
    private var hidden: HiddenLost!

    private let monday = Date(timeIntervalSince1970: 1_790_000_000.123)
    private let friday = Date(timeIntervalSince1970: 1_790_345_600)

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        hidden = process()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func process() -> HiddenLost {
        HiddenLost(defaults: defaults)
    }

    func testOnlyWhatWasHiddenIs() {
        XCTAssertFalse(hidden.hides("lamp", seen: monday))
        hidden.hide([("lamp", monday)])
        XCTAssertTrue(hidden.hides("lamp", seen: monday))
        // Another one, lost later, even at the same moment.
        XCTAssertFalse(hidden.hides("kitty", seen: monday))
    }

    func testItStaysHiddenInTheNextProcess() {
        hidden.hide([("lamp", monday)])
        XCTAssertTrue(process().hides("lamp", seen: monday))
    }

    func testBackInTouchAndLostAgainItIsShown() {
        hidden.hide([("lamp", monday)])
        XCTAssertFalse(hidden.hides("lamp", seen: friday))
        XCTAssertFalse(process().hides("lamp", seen: friday))
        hidden.hide([("lamp", friday)])
        XCTAssertTrue(process().hides("lamp", seen: friday))
    }

    func testSeveralAreHiddenTogetherAndOneByOne() {
        hidden.hide([("lamp", monday), ("kitty", friday)])
        hidden.hide([("ring", friday)])
        for (id, seen) in [("lamp", monday), ("kitty", friday), ("ring", friday)] {
            XCTAssertTrue(process().hides(id, seen: seen), id)
        }
    }

    func testSigningOutForgetsAll() {
        hidden.hide([("lamp", monday)])
        hidden.clear()
        XCTAssertFalse(hidden.hides("lamp", seen: monday))
        XCTAssertFalse(process().hides("lamp", seen: monday))
        XCTAssertNil(defaults.object(forKey: "hiddenLost"))
    }

    func testADeviceGoneFromTheListIsForgottenAndTheOthersAreKept() {
        hidden.hide([("lamp", monday), ("kitty", friday)])
        hidden.loaded(["kitty", "ring"])
        XCTAssertFalse(process().hides("lamp", seen: monday))
        XCTAssertTrue(process().hides("kitty", seen: friday))
        XCTAssertEqual(defaults.dictionary(forKey: "hiddenLost")?.count, 1)
    }

    func testWhatCannotBeReadIsNothingHidden() {
        defaults.set(["lamp": "x"], forKey: "hiddenLost")
        XCTAssertFalse(process().hides("lamp", seen: monday))
    }
}
