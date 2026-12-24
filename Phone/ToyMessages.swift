import Foundation

/// Decisions shared by Bluetooth callbacks and device refreshes.
enum ToyMessages {
    static let maxBytes = 4096

    /// Whether a device heard nearby belongs in the search. A toy says so with
    /// its service, unless it is this phone's already; a board with Wi-Fi with
    /// its setup service. The name alone is not enough: a toy that has its
    /// phone, this one or another, goes on saying the name, and it is no new board.
    static func waitsForSetup(toy: Bool, mine: Bool, wifiSetup: Bool) -> Bool {
        toy ? !mine : wifiSetup
    }

    static func needsSettings(throughPhone: Bool, near: Bool, applied: Bool) -> Bool {
        throughPhone && near && !applied
    }

    static func toyPressed(_ values: PartValues?, _ part: String, _ gesture: String, send: (JSONValue) -> Void) {
        let target = ButtonTarget(values?[part]?[gesture])
        switch target {
        case .nothing, .favorites: return
        case .contact, .anyone: send(target.json)
        }
    }

    static func writeContacts(_ people: [Contact], cached: inout Data?, rgb: (Contact) -> String,
                              send: ([String: Any]) -> Bool) {
        var rows: [[String: Any]] = []
        func message() -> [String: Any] { ["type": "contacts", "contacts": rows] }
        guard var bytes = try? JSONSerialization.data(withJSONObject: message()).count else { return }
        let ordered = people.filter(\.isClose) + people.filter { !$0.isClose }
        for person in ordered.prefix(40) {
            let row: [String: Any] = ["id": person.id, "label": String(person.label.unicodeScalars.prefix(24)),
                                      "close": person.isClose, "rgb": rgb(person)]
            guard let data = try? JSONSerialization.data(withJSONObject: row) else { return }
            bytes += data.count + (rows.isEmpty ? 0 : 1) // comma
            if bytes > maxBytes { break }
            rows.append(row)
        }
        let body = message()
        guard let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]),
              cached != data, send(body) else { return }
        cached = data
    }
}
