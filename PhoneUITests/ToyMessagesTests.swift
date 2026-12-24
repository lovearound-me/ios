import XCTest

final class ToyMessagesTests: XCTestCase {
    func testOnlyDirectPressesSend() {
        var sent: [JSONValue] = []
        let values: PartValues = ["btn": ["press": .object(["favorites": .bool(true)]),
                                          "long_press": .object(["contact": .string("c1")])]]
        ToyMessages.toyPressed(values, "btn", "press") { sent.append($0) }
        XCTAssertTrue(sent.isEmpty)
        ToyMessages.toyPressed(values, "btn", "long_press") { sent.append($0) }
        XCTAssertEqual(sent, [.object(["contact": .string("c1")])])
    }

    func testOnlyNearbyToysWithOutstandingSettingsNeedSync() {
        XCTAssertTrue(ToyMessages.needsSettings(throughPhone: true, near: true, applied: false))
        XCTAssertFalse(ToyMessages.needsSettings(throughPhone: false, near: true, applied: false))
        XCTAssertFalse(ToyMessages.needsSettings(throughPhone: true, near: false, applied: false))
        XCTAssertFalse(ToyMessages.needsSettings(throughPhone: true, near: true, applied: true))
    }

    func testAToyWithAPhoneIsNotANewBoard() {
        // Its phone's toy says only its name; waiting for a phone, its service too.
        XCTAssertFalse(ToyMessages.waitsForSetup(toy: false, mine: true, wifiSetup: false))
        XCTAssertFalse(ToyMessages.waitsForSetup(toy: false, mine: false, wifiSetup: false))
        XCTAssertFalse(ToyMessages.waitsForSetup(toy: true, mine: true, wifiSetup: false))
        XCTAssertTrue(ToyMessages.waitsForSetup(toy: true, mine: false, wifiSetup: false))
        // A board to be given its Wi-Fi, a known one too.
        XCTAssertTrue(ToyMessages.waitsForSetup(toy: false, mine: true, wifiSetup: true))
    }

    /// The night light's color and brightness changed one after the other, in
    /// either order, both stay; a late change doesn't switch it on again.
    func testOneFieldOfAnObjectChanges() {
        let night = JSONValue.object(["color": .string("#E86A9A"), "brightness": .int(10)])
        let both = JSONValue.object(["color": .string("#4E9BD8"), "brightness": .int(60)])
        XCTAssertEqual(night.with("color", .string("#4E9BD8"))?.with("brightness", .int(60)), both)
        XCTAssertEqual(night.with("brightness", .int(60))?.with("color", .string("#4E9BD8")), both)
        XCTAssertNil(JSONValue.string("off").with("color", .string("#4E9BD8")))
        XCTAssertNil(JSONValue.string("off").with("brightness", .int(60)))
    }

    func testContactsFitAndRetryAfterRefusal() throws {
        let people = (0..<45).map { Contact(id: String($0), label: String(repeating: "💚", count: 24),
                                          position: $0, close: $0 >= 43, color: nil) }
        var cached: Data?
        var calls = 0
        for _ in 0..<3 {
            ToyMessages.writeContacts(people, cached: &cached, rgb: { _ in "#112233" }) { _ in
                calls += 1
                return calls > 1
            }
        }
        XCTAssertEqual(calls, 2)
        let data = try XCTUnwrap(cached)
        XCTAssertLessThanOrEqual(data.count, 4096)
        let message = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rows = try XCTUnwrap(message["contacts"] as? [[String: Any]])
        XCTAssertEqual(rows.prefix(4).compactMap { $0["id"] as? String }, ["43", "44", "0", "1"])
        XCTAssertLessThan(rows.count, 40)
        XCTAssertEqual(rows.last?["label"] as? String, people[0].label)
        let extra = try JSONSerialization.data(withJSONObject: XCTUnwrap(rows.last))
        XCTAssertGreaterThan(data.count + extra.count + 1, 4096)
    }
}
