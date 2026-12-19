import Foundation

/// Devices whose «Нет связи с …» was put away by hand, each with when it was
/// last in touch: back in touch and lost again, it is another time, and the
/// hint is shown again. Kept on this iPhone.
/// Foundation only: PhoneUITests/HiddenLostTests.swift checks it on its own.
struct HiddenLost {
    /// By the device's id, the moment in milliseconds.
    private var hidden: [String: Int]
    private let defaults: UserDefaults

    private static let saved = "hiddenLost"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hidden = defaults.dictionary(forKey: Self.saved) as? [String: Int] ?? [:]
    }

    /// Whether the hint about this device, last in touch then, was put away.
    func hides(_ id: String, seen: Date) -> Bool {
        hidden[id] == Self.moment(seen)
    }

    mutating func hide(_ lost: [(id: String, seen: Date)]) {
        for device in lost { hidden[device.id] = Self.moment(device.seen) }
        save()
    }

    /// The server's list came (never after a failure to get it): who isn't
    /// in it any more is forgotten.
    mutating func loaded(_ ids: [String]) {
        let left = hidden.filter { ids.contains($0.key) }
        guard left != hidden else { return }
        hidden = left
        save()
    }

    /// Signed out.
    mutating func clear() {
        hidden = [:]
        save()
    }

    private static func moment(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 * 1000).rounded())
    }

    private func save() {
        if hidden.isEmpty {
            defaults.removeObject(forKey: Self.saved)
        } else {
            defaults.set(hidden, forKey: Self.saved)
        }
    }
}
