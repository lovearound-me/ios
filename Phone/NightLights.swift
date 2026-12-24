import Foundation

/// The color and the brightness each night light had when it was switched off
/// here, to come back with them: «off» on the server keeps neither.
/// The Android app's NightLights.kt.
/// Foundation only: PhoneUITests/NightLightsTests.swift checks it on its own.
struct NightLights {
    private let defaults: UserDefaults
    private static let key = "nightLights"

    init(defaults: UserDefaults) { self.defaults = defaults }

    func last(_ device: String, _ part: String) -> JSONValue? { saved[device]?[part] }

    func remember(_ device: String, _ part: String, _ light: JSONValue) {
        var all = saved
        all[device, default: [:]][part] = light
        save(all)
    }

    /// The server's list came (never after a failure to get it): what isn't
    /// in it any more is forgotten.
    func loaded(_ ids: [String]) {
        let all = saved
        let left = all.filter { ids.contains($0.key) }
        if left.count != all.count { save(left) }
    }

    /// Signed out.
    func clear() { save([:]) }

    /// By the device's id, then by the part's.
    private var saved: [String: [String: JSONValue]] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: [String: JSONValue]].self, from: $0) } ?? [:]
    }

    private func save(_ all: [String: [String: JSONValue]]) {
        if all.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
