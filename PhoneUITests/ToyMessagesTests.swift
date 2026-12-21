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
