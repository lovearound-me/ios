import Foundation

/// The kinds of device as every app shows them: the group in «Устройства»,
/// the icon and the kind's name, the status line and what its card holds.
/// The other apps have the same model (server
/// docs/superpowers/specs/2026-12-10-device-cards-design.md, Android's
/// DeviceKinds.kt).
enum DeviceGroup: CaseIterable {
    /// «Приложения»: they sign in as the person and have no token.
    case apps
    /// «Часы, лампы, платы»: everything else, kinds this app doesn't know too.
    case things
}

enum CardSection {
    case parts, receive, who, book, does, name, link, token, check
}

/// «Убрать из списка» (it comes back by itself), «Отвязать Telegram», «Отключить».
enum Removal {
    case hide, unlink, disconnect
}

struct KindInfo {
    let group: DeviceGroup
    /// An SF Symbol.
    let symbol: String
    let name: String
}

enum Kinds {
    static let phones: Set<String> = ["ios", "android"]
    static let computers: Set<String> = ["macos", "windows", "linux"]
    static let watches: Set<String> = ["watch", "watchos", "wearos"]
    /// The kinds before the server's move: their list line is as it was.
    static let made: Set<String> = ["lamp", "toy", "custom"]

    /// Kind names other than «Телефон Android», «Часы…», «Лампа»… are not translated.
    static func info(_ kind: String?) -> KindInfo {
        switch kind {
        case "ios": return KindInfo(group: .apps, symbol: "iphone", name: "iPhone")
        case "android": return KindInfo(group: .apps, symbol: "smartphone", name: tr("Телефон Android"))
        case "macos": return KindInfo(group: .apps, symbol: "laptopcomputer", name: "Mac")
        case "windows": return KindInfo(group: .apps, symbol: "desktopcomputer", name: "Windows")
        case "linux": return KindInfo(group: .apps, symbol: "desktopcomputer", name: "Linux")
        case "telegram": return KindInfo(group: .apps, symbol: "paperplane", name: "Telegram")
        case "watchos": return KindInfo(group: .things, symbol: "applewatch", name: "Apple Watch")
        case "wearos": return KindInfo(group: .things, symbol: "applewatch", name: tr("Часы Wear OS"))
        case "watch": return KindInfo(group: .things, symbol: "applewatch", name: tr("Часы"))
        case "lamp": return KindInfo(group: .things, symbol: "lamp.table", name: tr("Лампа"))
        case "toy": return KindInfo(group: .things, symbol: "lamp.table", name: tr("Игрушка"))
        case "custom": return KindInfo(group: .things, symbol: "cpu", name: tr("Своя плата"))
        default: return KindInfo(group: .things, symbol: "memorychip", name: tr("Устройство"))
        }
    }

    /// The list by group, «Приложения» first, each in the server's order;
    /// empty groups are left out.
    static func groups(_ devices: [Device]) -> [(DeviceGroup, [Device])] {
        DeviceGroup.allCases
            .map { group in (group, devices.filter { info($0.kind).group == group }) }
            .filter { !$0.1.isEmpty }
    }

    /// A time the server sent (RFC 3339, with or without fractions).
    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let full = ISO8601DateFormatter()
        full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return full.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// «5 минут назад», in the app's language.
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: Strings.lang)
        // «сейчас», not «через 0 секунд», for a moment ago.
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: min(date, now), relativeTo: now)
    }

    /// «08:00» today or within a day; with the date further ahead.
    static func time(_ date: Date, now: Date = Date(), zone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = zone
        formatter.locale = Locale(identifier: Strings.lang)
        if date.timeIntervalSince(now) < 20 * 3600 {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.setLocalizedDateFormatFromTemplate("dMMM HH:mm")
        }
        return formatter.string(from: date)
    }

    /// «принимает и отправляет», «принимает», «отправляет», «не принимает».
    static func does(_ device: Device) -> String {
        switch (device.receives, device.sends) {
        case (true, true): return tr("принимает и отправляет")
        case (true, false): return tr("принимает")
        case (false, true): return tr("отправляет")
        case (false, false): return tr("не принимает")
        }
    }

    /// What follows «<kind name> · » in the list: the first of these that
    /// applies. `own`: the device this iPhone is.
    static func status(_ device: Device, own: Bool = false, now: Date = Date(), zone: TimeZone = .current) -> DeviceStatus {
        if own { return DeviceStatus(text: tr("это устройство"), tone: .ok) }
        if device.isPhone {
            if let till = device.pausedTill(now) {
                // A pause «until I resume» goes far ahead.
                if till.timeIntervalSince(now) > 365 * 86400 { return DeviceStatus(text: tr("Пауза")) }
                return DeviceStatus(text: tr("на паузе до {time}", ["time": time(till, now: now, zone: zone)]))
            }
            return DeviceStatus(text: does(device))
        }
        if device.isTelegram {
            return device.blocked == true ? DeviceStatus(text: tr("Не принимает: бот заблокирован"), tone: .danger)
                : DeviceStatus(text: does(device))
        }
        if device.isWatch { return DeviceStatus(text: does(device)) }
        if device.isComputer || made.contains(device.kind ?? "") {
            if device.throughPhone { return DeviceStatus(text: tr("через телефон")) }
            if device.online == true { return DeviceStatus(text: "● " + tr("в сети"), tone: .ok) }
            if let seen = date(device.last_seen_at) {
                return DeviceStatus(text: tr("был в сети {ago}", ["ago": ago(seen, now: now)]))
            }
            return DeviceStatus(text: tr("ещё не подключался"))
        }
        return DeviceStatus(text: does(device))
    }

    /// The card's rows, in order.
    static func sections(_ device: Device) -> [CardSection] {
        if info(device.kind).group == .apps { return [.receive, .who, .name] }
        let about = device.about
        var sections: [CardSection] = []
        if let about, !about.shownParts.isEmpty { sections.append(.parts) }
        sections.append(.who)
        if device.isWatch || (about != nil && device.may("send")) { sections.append(.book) }
        sections += [.does, .name]
        if device.bluetoothSetup { sections.append(.link) }
        if !device.paired && !device.isWatch && !device.throughPhone { sections.append(.token) }
        if about != nil { sections.append(.check) }
        return sections
    }

    static func removal(_ device: Device) -> Removal {
        if device.isTelegram { return .unlink }
        return info(device.kind).group == .apps ? .hide : .disconnect
    }
}

/// A status line and how it is coloured.
struct DeviceStatus: Equatable {
    enum Tone { case plain, ok, danger }
    let text: String
    var tone: Tone = .plain
}

extension Device {
    var isPhone: Bool { Kinds.phones.contains(kind ?? "") }
    var isComputer: Bool { Kinds.computers.contains(kind ?? "") }
    var isTelegram: Bool { kind == "telegram" }
    var isWatch: Bool { Kinds.watches.contains(kind ?? "") }
    var isApp: Bool { Kinds.info(kind).group == .apps }

    /// When a phone's pause ends, if it is still ahead.
    func pausedTill(_ now: Date = Date()) -> Date? {
        guard let till = Kinds.date(paused_until), till > now else { return nil }
        return till
    }
}
