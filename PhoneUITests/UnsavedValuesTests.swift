import XCTest

/// A setting being saved is not undone by an answer that doesn't have it yet.
/// Plain logic: no app is launched.
final class UnsavedValuesTests: XCTestCase {
    private var unsaved = UnsavedValues()

    private func lamp(_ brightness: Int?) -> PartValues {
        var ring: [String: JSONValue] = ["color": .string("#E86A9A")]
        if let brightness { ring["brightness"] = .int(brightness) }
        return ["ring": ring]
    }

    private func set(_ brightness: Int) { unsaved.change("d1", "ring", "brightness", .int(brightness)) }

    func testAnAnswerKeepsWhatWaitsAndWhatIsOnItsWay() {
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(50))
        XCTAssertNil(unsaved.onTop(of: nil, "d1"))
        set(20)
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(20))
        _ = unsaved.take("d1")
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(20))
        set(30)
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(30))
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d2"), lamp(50))
    }

    func testNullOnItsWayStaysTheDefault() {
        unsaved.change("d1", "ring", "brightness", .null)
        _ = unsaved.take("d1")
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(nil))
    }

    func testAnAnswerAskedForBeforeASaveIsStale() {
        let asked = unsaved.mark
        set(20)
        _ = unsaved.take("d1")
        XCTAssertFalse(unsaved.isStale("d1", since: asked))
        unsaved.saved("d1")
        XCTAssertTrue(unsaved.isStale("d1", since: asked))
        XCTAssertFalse(unsaved.isStale("d2", since: asked))
        XCTAssertFalse(unsaved.isStale("d1", since: unsaved.mark))
        XCTAssertEqual(unsaved.onTop(of: lamp(70), "d1"), lamp(70))
    }

    func testAnAnswerFromBeforeASignOutIsNobodys() {
        let asked = unsaved.mark
        set(20)
        unsaved.clear()
        XCTAssertTrue(unsaved.isOver(asked))
        XCTAssertFalse(unsaved.isOver(unsaved.mark))
        XCTAssertFalse(unsaved.has("d1"))
    }

    func testARemovedDeviceTakesItsChangesAlongAndOldListsAreStale() {
        let asked = unsaved.mark
        set(20)
        _ = unsaved.take("d1")
        set(30)
        unsaved.forget("d1")
        XCTAssertFalse(unsaved.has("d1"))
        XCTAssertNotEqual(unsaved.mark, asked)
        XCTAssertTrue(unsaved.isStale("d1", since: asked))
        XCTAssertFalse(unsaved.isStale("d2", since: asked))
    }

    func testARefusedValueIsForgotten() {
        let asked = unsaved.mark
        set(20)
        _ = unsaved.take("d1")
        unsaved.refused("d1")
        XCTAssertFalse(unsaved.has("d1"))
        XCTAssertFalse(unsaved.isStale("d1", since: asked))
        XCTAssertEqual(unsaved.onTop(of: lamp(50), "d1"), lamp(50))
    }

    func testARefusalIsCountedOnceAndASaveIsNone() {
        set(20)
        _ = unsaved.take("d1")
        unsaved.saved("d1")
        unsaved.refused("d1")
        XCTAssertEqual(unsaved.refusals("d1"), 0)
        set(30)
        _ = unsaved.take("d1")
        unsaved.refused("d1")
        unsaved.refused("d1")
        XCTAssertEqual(unsaved.refusals("d1"), 1)
    }

    func testAnAnswerAskedForBeforeTheCardWasEditedIsStale() {
        let asked = unsaved.mark
        unsaved.edited("d1")
        XCTAssertTrue(unsaved.isStale("d1", since: asked))
        XCTAssertFalse(unsaved.isStale("d1", since: unsaved.mark))
    }

    func testOneRequestAtATimeAndARetryTakesTheNewer() {
        XCTAssertNil(unsaved.take("d1"))
        set(20)
        unsaved.change("d1", "ring", "color", .string("random"))
        XCTAssertNotNil(unsaved.take("d1"))
        set(30)
        XCTAssertNil(unsaved.take("d1"))
        unsaved.retry("d1")
        XCTAssertEqual(unsaved.take("d1"), ["ring": ["brightness": .int(30), "color": .string("random")]])
    }
}
