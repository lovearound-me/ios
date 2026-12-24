import Foundation

/// Settings of devices changed here that the server's answers may not have
/// yet: what waits to be sent, and what is on its way. An answer read before a
/// save must not undo it on the screen. The Android app's UnsavedValues.kt.
/// Foundation only: PhoneUITests/UnsavedValuesTests.swift checks it on its own.
struct UnsavedValues {
    private var waiting: [String: PartValues] = [:]
    private var sending: [String: PartValues] = [:]
    /// Counts the saves the server took: an answer asked for before one may be
    /// older than it.
    private var saves: [String: Int] = [:]

    /// Counts the saves the server refused.
    private var refusals: [String: Int] = [:]

    /// Counts the sign-outs: an answer asked for before one is nobody's.
    private var session = 0

    /// What an answer can know of: taken before asking the server. A list
    /// whose mark is not the one now may be older than a save: it is asked
    /// for again, never mixed with what is on the screen.
    struct Mark: Equatable {
        fileprivate let session: Int
        fileprivate let saves: [String: Int]
    }

    var mark: Mark { Mark(session: session, saves: saves) }

    /// Whether the person signed out since.
    func isOver(_ mark: Mark) -> Bool { mark.session != session }

    mutating func change(_ id: String, _ part: String, _ setting: String, _ value: JSONValue) {
        waiting[id, default: [:]][part, default: [:]][setting] = value
    }

    func isSending(_ id: String) -> Bool { sending[id] != nil }

    func has(_ id: String) -> Bool { waiting[id] != nil || sending[id] != nil }

    /// What to send now; nil: nothing, or a request is on its way.
    mutating func take(_ id: String) -> PartValues? {
        guard sending[id] == nil, let values = waiting.removeValue(forKey: id) else { return nil }
        sending[id] = values
        return values
    }

    mutating func saved(_ id: String) {
        if sending.removeValue(forKey: id) != nil { saves[id, default: 0] += 1 }
    }

    /// The card was changed on the server otherwise (its name, what it may
    /// do): an answer asked for before is older.
    mutating func edited(_ id: String) {
        saves[id, default: 0] += 1
    }

    /// The server said no: the values are forgotten.
    mutating func refused(_ id: String) {
        if sending.removeValue(forKey: id) != nil { refusals[id, default: 0] += 1 }
    }

    func refusals(_ id: String) -> Int { refusals[id] ?? 0 }

    /// To be sent again, with anything newer on top.
    mutating func retry(_ id: String) {
        guard var again = sending.removeValue(forKey: id) else { return }
        for (part, settings) in waiting[id] ?? [:] {
            again[part, default: [:]].merge(settings) { _, newer in newer }
        }
        waiting[id] = again
    }

    /// The device is removed: its changes go with it, and a list asked for
    /// before has it still.
    mutating func forget(_ id: String) {
        waiting[id] = nil
        sending[id] = nil
        saves[id, default: 0] += 1
    }

    /// The person signed out.
    mutating func clear() {
        waiting = [:]
        sending = [:]
        saves = [:]
        refusals = [:]
        session += 1
    }

    /// Whether an answer about this device, asked for at `mark`, may be older
    /// than a save.
    func isStale(_ id: String, since mark: Mark) -> Bool {
        saves[id] != mark.saves[id]
    }

    /// The server's values with what was changed here since. `.null` is back
    /// to the default.
    func onTop(of values: PartValues?, _ id: String) -> PartValues? {
        var out = values
        for changes in [sending[id], waiting[id]] {
            for (part, settings) in changes ?? [:] {
                for (setting, value) in settings {
                    out = out ?? [:]
                    out?[part, default: [:]][setting] = value == .null ? nil : value
                }
            }
        }
        return out
    }
}
