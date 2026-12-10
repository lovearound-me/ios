import Foundation

/// What quietly keeps hearts away, for the hints at the top of the home
/// screen: devices that have gone quiet, Telegram blocked.
enum Hints {
    /// A device that takes hearts by itself counts as lost after this long out of touch.
    static let lostAfter: TimeInterval = 6 * 3600

    /// Lamps, boards and other things that take hearts over their own
    /// connection and have been out of touch for `lostAfter`: a changed
    /// Wi-Fi password, a plug pulled. Not apps or watches (a closed laptop
    /// is normal), not toys a phone talks for (Bluetooth has its own hint).
    static func lost(_ devices: [Device], now: Date = Date()) -> [Device] {
        devices.filter { device in
            guard device.receives, device.online == false, !device.throughPhone, !device.isWatch,
                  Kinds.info(device.kind).group == .things,
                  let seen = Kinds.date(device.last_seen_at) else { return false }
            return now.timeIntervalSince(seen) >= lostAfter
        }
    }

    /// Telegram that stopped taking hearts because the person blocked the bot.
    static func blockedTelegram(_ devices: [Device]) -> Device? {
        devices.first { $0.isTelegram && $0.blocked == true }
    }
}
