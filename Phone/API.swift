import Foundation
import os

/// One of the person's own devices: a phone, a computer, Telegram, a watch,
/// a lamp, a board (DeviceKinds.swift).
struct Device: Codable, Identifiable, Equatable {
    let id: String
    var kind: String?
    var name: String
    var capabilities: [String]
    var last_seen_at: String?
    /// What a device paired by code asked for: the most it may do. None for
    /// a board made in an app, which may do anything and can get a new token.
    var requested_capabilities: [String]? = nil
    /// Whether it takes hearts from anyone in the world; none: as it asks.
    var accept_anyone: Bool? = nil
    var quiet_hours: QuietHours? = nil
    // Device protocol v1 (DeviceParts.swift). How it joined: app | code | bluetooth.
    var setup: String? = nil
    /// "phone": a Bluetooth-only toy this phone talks for; else the server does.
    var link: String? = nil
    var tz: String? = nil
    var book: DeviceBook? = nil
    /// A socket of it is open now; none for a toy the phone talks for.
    var online: Bool? = nil
    var about: DeviceAbout? = nil
    /// What the owner wants, as a revision, and the last one the device applied.
    var rev: String? = nil
    var values: PartValues? = nil
    var applied: String? = nil
    var battery: Int? = nil
    /// A phone's pause, while set: shown, changed only on that phone.
    var paused_until: String? = nil
    /// Telegram: the person blocked the bot, so nothing reaches the chat.
    var blocked: Bool? = nil

    var receives: Bool { capabilities.contains("receive") }
    var sends: Bool { capabilities.contains("send") }
    var paired: Bool { requested_capabilities != nil }

    /// Whether `capability` may be switched on: anything for a board, only
    /// what it asked for for a paired device.
    func may(_ capability: String) -> Bool {
        requested_capabilities?.contains(capability) ?? true
    }
}

/// A daily window when a device gets no hearts at all, in the time zone of
/// the phone that set it. The server keeps it; nothing is held for later.
struct QuietHours: Codable, Equatable {
    var from: String
    var to: String
    var tz: String
}

extension QuietHours {
    /// Whether `date` falls in the window, in its own time zone, `from`
    /// inclusive: as the server's quiet.rs.
    func contains(_ date: Date) -> Bool {
        guard let from = Self.minutes(from), let to = Self.minutes(to), from != to else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: tz) ?? .current
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return from < to ? (from <= now && now < to) : (now >= from || now < to)
    }

    private static func minutes(_ hhmm: String) -> Int? {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return parts[0] * 60 + parts[1]
    }
}

/// What changes on a device; nil fields stay as they are.
struct DeviceChange {
    var name: String?
    var capabilities: [String]?
    var acceptAnyone: Bool?
    /// `.some(nil)` turns quiet hours off.
    var quietHours: QuietHours??
    var book: DeviceBook?
    /// A phone's pause; `.some(nil)` lifts it.
    var pausedUntil: Date??

    var body: [String: Any] {
        var body: [String: Any] = [:]
        if let book { body["book"] = book.body }
        if let name { body["name"] = name }
        if let capabilities { body["capabilities"] = capabilities }
        if let acceptAnyone { body["accept_anyone"] = acceptAnyone }
        if let pausedUntil {
            body["paused_until"] = pausedUntil.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull()
        }
        if let quietHours {
            if let hours = quietHours {
                body["quiet_hours"] = ["from": hours.from, "to": hours.to, "tz": hours.tz]
            } else {
                body["quiet_hours"] = NSNull()
            }
        }
        return body
    }

    func applied(to device: Device) -> Device {
        var device = device
        if let name { device.name = name }
        if let capabilities { device.capabilities = capabilities }
        if let acceptAnyone { device.accept_anyone = acceptAnyone }
        if let quietHours { device.quiet_hours = quietHours }
        if let book { device.book = book }
        if let pausedUntil { device.paused_until = pausedUntil.map { ISO8601DateFormatter().string(from: $0) } }
        return device
    }
}

struct Me: Codable {
    let uid: String
    let invite_url: String
}

/// What a device showing a code asked for (POST /v1/pairing/find).
struct PairingCard: Codable, Equatable {
    let name: String
    let kind: String?
    let capabilities: [String]
}

enum APIError: LocalizedError {
    case status(Int, String)
    /// 429: a limit; how many seconds until it lets go, when the server said.
    case limited(Int?)
    case network
    /// 409 `idempotency_repeat`: a repeat with the same `Idempotency-Key`; the
    /// first did reach the server, and no answer comes again.
    case done

    /// 403 email_not_verified: the account's address is to be confirmed first
    /// (AppModel shows «Проверь почту»). Never a 401, which would sign out.
    var notVerified: Bool {
        if case .status(403, "email_not_verified") = self { return true }
        return false
    }

    /// A 13th close person: «Рядом» holds 12.
    var tooManyClose: Bool {
        if case .status(409, "too many close") = self { return true }
        return false
    }

    var status: Int {
        if case .status(let code, _) = self { return code }
        if case .limited = self { return 429 }
        return 0
    }

    /// The server's `code`, for programs: "offline", "too_many", "no_about".
    var code: String {
        if case .status(_, let text) = self { return text }
        if case .limited = self { return "too_many" }
        return ""
    }

    /// «Слишком много попыток, попробуй через минуту / несколько минут / час»:
    /// by the server's `retry_after`, an hour when it is not known.
    static func tooMany(_ seconds: Int?) -> String {
        guard let seconds else { return tr("Слишком много попыток, попробуй через час") }
        if seconds <= 90 { return tr("Слишком много попыток, попробуй через минуту") }
        if seconds <= 20 * 60 { return tr("Слишком много попыток, попробуй через несколько минут") }
        return tr("Слишком много попыток, попробуй через час")
    }

    var errorDescription: String? {
        if case .network = self { return tr("Нет связи, проверь интернет") }
        if case .limited(let seconds) = self { return Self.tooMany(seconds) }
        if case .status(400, "that is your own invite") = self { return tr("Это твоя собственная ссылка") }
        if case .status(400, "not an invite code") = self { return tr("Не похоже на ссылку-приглашение") }
        if case .status(400, "too many contacts") = self { return tr("В списке уже 200 человек") }
        if tooManyClose { return tr("Рядом уже 12 человек: сначала убери кого-нибудь.") }
        if case .status(409, "too_many_devices") = self { return tr("Устройств уже много, отключи лишние") }
        // A new token for a device paired by code: it has none of its own.
        if case .status(409, "no_token") = self { return tr("Подключи заново по коду") }
        if notVerified { return tr("Сначала подтверди почту") }
        switch status {
        case 401: return tr("Сервер не принял вход, попробуй чуть позже")
        case 404: return tr("Не нашли")
        case 409: return tr("Уже есть в списке")
        default: return tr("Сервер не ответил, попробуй ещё раз")
        }
    }
}

/// needed-server's REST API (server repo, docs/schema.md), as the Mac app
/// calls it, with a Firebase ID token.
@MainActor
final class API {
    private let auth: Auth
    /// The server refused the account until its address is confirmed.
    var onNotVerified: (() -> Void)?

    init(auth: Auth) {
        self.auth = auth
    }

    func me() async throws -> Me {
        try decode(Me.self, try await request("GET", "v1/me"))
    }

    func contacts() async throws -> [Contact] {
        struct List: Codable { let contacts: [Contact] }
        return try decode(List.self, try await request("GET", "v1/contacts")).contacts
    }

    /// Answers the same whether or not the code belongs to anyone.
    /// A repeat that finds it already added reads the list and takes it from there.
    func addContact(code: String, label: String, close: Bool, color: Int) async throws -> Contact {
        do {
            return try decode(Contact.self, try await request("POST", "v1/contacts", body: ["code": code, "label": label, "close": close, "color": color],
                                                              key: Self.newKey()))
        } catch APIError.done {
            let added = try await contacts().filter { $0.invite_url?.hasSuffix("/\(code)") ?? false || $0.label == label }
            guard let contact = added.last else { throw APIError.status(404, "") }
            return contact
        }
    }

    func updateContact(_ id: String, label: String? = nil, position: Int? = nil, close: Bool? = nil, color: Int? = nil) async throws {
        var body: [String: Any] = [:]
        if let label { body["label"] = label }
        if let position { body["position"] = position }
        if let close { body["close"] = close }
        if let color { body["color"] = color }
        _ = try await request("PATCH", "v1/contacts/\(id)", body: body)
    }

    func deleteContact(_ id: String) async throws {
        _ = try await request("DELETE", "v1/contacts/\(id)")
    }

    func signal(_ contactID: String) async throws {
        try await event(["type": "signal", "to": ["contact": contactID]], key: Self.newKey())
    }

    /// 202 even with nobody online to take it; 429 if one already went this hour.
    func signalAnyone() async throws {
        try await event(["type": "signal", "to": ["anyone": true]], key: Self.newKey())
    }

    /// A `POST /v1/events`, once: a repeat that finds it done is done.
    private func event(_ body: [String: Any], key: String) async throws {
        do {
            _ = try await request("POST", "v1/events", body: body, key: key)
        } catch APIError.done {}
    }

    func devices() async throws -> [Device] {
        struct List: Codable { let devices: [Device] }
        return try decode(List.self, try await request("GET", "v1/devices")).devices
    }

    /// The token comes back only here, once.
    func addDevice(name: String, capabilities: [String]) async throws -> (Device, String) {
        struct Created: Codable { let device: Device; let token: String }
        let body: [String: Any] = ["name": name, "kind": "custom", "capabilities": capabilities]
        let created = try decode(Created.self, try await request("POST", "v1/devices", body: body, key: Self.newKey()))
        return (created.device, created.token)
    }

    /// A board set up over Bluetooth, once it has joined Wi-Fi: its token
    /// goes to it over Bluetooth and is never shown. `key`: the same for a
    /// setup's tries, so a repeat after a lost answer makes no second device.
    func addBluetoothBoard(name: String, capabilities: [String], key: String) async throws -> (Device, String) {
        struct Created: Codable { let device: Device; let token: String }
        let body: [String: Any] = ["name": name, "setup": "bluetooth", "capabilities": capabilities,
                                   "tz": TimeZone.current.identifier]
        let created = try decode(Created.self, try await request("POST", "v1/devices", body: body, key: key))
        return (created.device, created.token)
    }

    /// A Bluetooth-only toy: no token, this phone talks to the server for it.
    /// `key` as for a board.
    func addToy(name: String, capabilities: [String], key: String) async throws -> Device {
        struct Created: Codable { let device: Device }
        let body: [String: Any] = ["name": name, "setup": "bluetooth", "link": "phone", "capabilities": capabilities,
                                   "tz": TimeZone.current.identifier]
        return try decode(Created.self, try await request("POST", "v1/devices", body: body, key: key)).device
    }

    /// Merged into what was set before; `null` is back to the default. The
    /// device as it is after. At most 10 a minute per device (429 too_many).
    func setDeviceValues(_ id: String, _ values: PartValues) async throws -> Device {
        let body: [String: Any] = ["values": values.mapValues { $0.mapValues(\.any) }]
        return try decode(Device.self, try await request("PATCH", "v1/devices/\(id)/settings", body: body))
    }

    /// «Пробное сердечко»: a heart on that one device, as it is set now. 409
    /// "offline" without an open socket of it.
    func previewDevice(_ id: String) async throws {
        _ = try await request("POST", "v1/devices/\(id)/preview")
    }

    /// For a toy this phone talks for: what it is made of → its `settings`
    /// message, to write to it.
    func putToyAbout(_ id: String, about: [String: Any]) async throws -> [String: Any] {
        let data = try await request("PUT", "v1/devices/\(id)/about", body: about)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    /// For the same toy: the revision it applied, its battery.
    func postToyState(_ id: String, rev: String?, battery: Int?) async throws {
        var body: [String: Any] = [:]
        if let rev { body["rev"] = rev }
        if let battery { body["battery"] = battery }
        guard !body.isEmpty else { return }
        _ = try await request("POST", "v1/devices/\(id)/state", body: body)
    }

    /// A toy's button: the target is a signal's `to`, pasted as it is.
    func signal(to target: Any) async throws {
        try await event(["type": "signal", "to": target], key: Self.newKey())
    }

    func deleteDevice(_ id: String) async throws {
        _ = try await request("DELETE", "v1/devices/\(id)")
    }

    /// The device as it is after the change.
    func updateDevice(_ id: String, _ change: DeviceChange) async throws -> Device {
        try decode(Device.self, try await request("PATCH", "v1/devices/\(id)", body: change.body))
    }

    /// A board's new token, shown only now; the old one stops working at once.
    func newDeviceToken(_ id: String) async throws -> String {
        struct Issued: Codable { let token: String }
        return try decode(Issued.self, try await request("POST", "v1/devices/\(id)/token")).token
    }

    /// The card for six digits a device shows; 404 for a wrong or old code.
    func findPairing(_ code: String) async throws -> PairingCard {
        try decode(PairingCard.self, try await request("POST", "v1/pairing/find", body: ["code": code]))
    }

    /// The device joins this account; its token goes to the device, not here.
    func confirmPairing(_ code: String) async throws {
        _ = try await request("POST", "v1/pairing/confirm", body: ["code": code])
    }

    /// This iPhone as a device of the account (kind `ios`): no token, it
    /// signs in as its person.
    func makePhone(name: String) async throws -> Device {
        struct Created: Codable { let device: Device }
        let body: [String: Any] = ["kind": "ios", "name": name, "capabilities": ["receive"]]
        return try decode(Created.self, try await request("POST", "v1/devices", body: body, key: Self.newKey())).device
    }

    /// Apple's address of this iPhone for its own device; the server drops
    /// the one an older build gave with `PUT /v1/push`.
    func putDevicePush(_ id: String, token: String, sandbox: Bool) async throws {
        _ = try await request("PUT", "v1/devices/\(id)/push", body: ["token": token, "sandbox": sandbox])
    }

    /// Before this iPhone had a device of its own (and when it can't make
    /// one): where its notifications go, and when not (docs/schema.md,
    /// /v1/push). The token is Apple's address of the app on this iPhone.
    func putPush(token: String, sandbox: Bool, anyone: Bool, pausedUntil: Date?, quietHours: QuietHours?) async throws {
        var body: [String: Any] = ["token": token, "sandbox": sandbox, "anyone": anyone]
        body["paused_until"] = pausedUntil.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull()
        body["quiet_hours"] = quietHours.map { ["from": $0.from, "to": $0.to, "tz": $0.tz] } ?? NSNull()
        _ = try await request("PUT", "v1/push", body: body)
    }

    /// This iPhone takes no more notifications for the account.
    func deletePush(token: String) async throws {
        _ = try await request("DELETE", "v1/push", body: ["token": token])
    }

    func deleteMe() async throws {
        _ = try await request("DELETE", "v1/me")
    }

    /// A fresh `Idempotency-Key`: one per thing to create, kept for its repeats.
    static func newKey() -> String {
        UUID().uuidString
    }

    private static let log = Logger(subsystem: "me.lovearound.ios", category: "api")

    /// Failures where the request never left the phone: no network yet, the
    /// host not reached. Any request may go again.
    private static let neverSent: Set<URLError.Code> = [.notConnectedToInternet, .cannotConnectToHost,
                                                        .cannotFindHost, .dnsLookupFailed]

    /// POSTs that do the same however often they come.
    private static let samePOSTs = ["v1/pairing/find"]

    /// `key`: sent as `Idempotency-Key` with a POST that creates something,
    /// so the server does it once: a repeat (ours below, or a caller's) of a
    /// new device gets that device with a new token, any other 409
    /// `idempotency_repeat` (`APIError.done`), and one that came while the
    /// first still runs waits for it here.
    private func request(_ method: String, _ path: String, body: [String: Any]? = nil, key: String? = nil) async throws -> Data {
        // A POST that creates is repeated only with its key: without one, a
        // request that did reach the server would make a second thing.
        let repeatable = method != "POST" || key != nil || Self.samePOSTs.contains(path)
        var refreshed = false
        var retried = false
        var waited = 0
        while true {
            var req = URLRequest(url: Config.apiBase.appendingPathComponent(path))
            req.httpMethod = method
            let token = try await auth.token(forceRefresh: refreshed)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(Config.client, forHTTPHeaderField: "X-Client")
            if let key { req.setValue(key, forHTTPHeaderField: "Idempotency-Key") }
            if let body {
                req.httpBody = try JSONSerialization.data(withJSONObject: body)
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            let data: Data
            let resp: URLResponse
            do {
                (data, resp) = try await URLSession.shared.data(for: req)
            } catch {
                let code = (error as? URLError)?.code
                Self.log.error("\(method, privacy: .public) \(path, privacy: .public): URLError \(code?.rawValue ?? 0, privacy: .public) \(error.localizedDescription, privacy: .public)")
                // Once more, a moment later: a pooled connection the load
                // balancer had closed (-1005: iOS repeats a GET by itself, not
                // a POST), or the network not quite back after a while away.
                if !retried, let code, (code == .networkConnectionLost && repeatable) || Self.neverSent.contains(code) {
                    retried = true
                    try? await Task.sleep(nanoseconds: code == .networkConnectionLost ? 300_000_000 : 1_000_000_000)
                    continue
                }
                throw APIError.network
            }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            // Once more with a fresh token. Refused again, it stays a 401 and
            // the session is kept: Firebase has just renewed it, so the fault
            // is on the server's side, and signing out would not mend it.
            if status == 401 && !refreshed {
                refreshed = true
                continue
            }
            guard (200..<300).contains(status) else {
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                let code = json?["code"] as? String
                // Our repeat came while the first with this key still runs on
                // the server: wait as it says and ask again, a few times.
                if status == 409, code == "idempotency_in_flight", waited < 3 {
                    waited += 1
                    let header = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After").flatMap { Int($0) }
                    let seconds = min(max((json?["retry_after"] as? NSNumber)?.intValue ?? header ?? 1, 1), 5)
                    try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                    continue
                }
                if status == 409, code == "idempotency_repeat" { throw APIError.done }
                if status == 429 {
                    // The body first: the header is the same, and older servers sent only it.
                    let header = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After").flatMap { Int($0) }
                    throw APIError.limited((json?["retry_after"] as? NSNumber)?.intValue ?? header)
                }
                // `error` is for people and may change; the texts matched in
                // APIError are the old ones, kept. `code` is for programs.
                let known = ["offline", "no_about", "phone_link", "server_link", "too_many", "bad_value", "no_send",
                             "too_many_devices", "no_token", "idempotency_in_flight"]
                if let code, known.contains(code) {
                    throw APIError.status(status, code)
                }
                let error = APIError.status(status, json?["error"] as? String ?? "")
                if error.notVerified { onNotVerified?() }
                throw error
            }
            return data
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}
