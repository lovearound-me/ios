import SwiftUI

/// Screens for screenshots and UI tests: `--demo <name>` fills the app with
/// made-up people and never touches the network. scripts/screenshots.sh
/// walks them all.
struct Demo {
    let name: String

    static let names = ["signin", "home", "sent", "anyone", "anyoneSending", "anyoneWait", "empty", "signal", "paused", "offHere", "notifyOff", "hints", "hintsHidden",
                        "book", "contact", "add", "choose", "toys", "board", "pair", "device", "deviceWho",
                        "deviceDoes", "deviceBoard",
                        "connect", "nearby", "confirmBoard", "wifi", "connected", "toyNotice",
                        "deviceParts", "light", "lightNight", "button", "toy", "devicePhone", "devicePaused", "deviceComputer",
                        "deviceTelegram", "deviceWatch", "deviceUnknown", "deviceOwn", "settings", "settingsAccount", "settingsWho", "notifyLook", "notifyIntro",
                        "how", "start", "verify", "verifyOld"]

    /// A made-up name: the Russian one in Russian, the English one elsewhere.
    static func said(_ russian: String, _ english: String) -> String {
        Strings.lang == "ru" ? russian : english
    }

    static func fromArguments() -> Demo? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--demo"), i + 1 < args.count else { return nil }
        return Demo(name: args[i + 1])
    }

    /// A sheet's screen, shown on its own.
    enum Page {
        case contact, add, choose, board, pair
    }

    var page: Page? {
        switch name {
        case "contact": return .contact
        case "add": return .add
        case "choose": return .choose
        case "board": return .board
        case "pair": return .pair
        default: return nil
        }
    }

    static let contacts: [Contact] = [
        Contact(id: "1", label: Demo.said("Мама", "Mom"), position: 0, close: true, color: 1, invite_url: "https://lovearound.me/i/K7MXR-2QHP9"),
        Contact(id: "2", label: Demo.said("Аня", "Anna"), position: 1, close: true, color: 2, invite_url: "https://lovearound.me/i/B3NWT-8FJD4"),
        Contact(id: "3", label: Demo.said("Оля", "Olivia"), position: 2, close: true, color: 3),
        Contact(id: "4", label: Demo.said("Лёша", "Alex"), position: 3, close: true, color: 5),
        Contact(id: "5", label: Demo.said("Петя", "Peter"), position: 4, close: true, color: 4),
        Contact(id: "6", label: Demo.said("Бабушка", "Grandma"), position: 5, close: true, color: 0),
        Contact(id: "7", label: Demo.said("Ваня", "John"), position: 6, close: false, color: 10),
        Contact(id: "8", label: Demo.said("Дима", "Dan"), position: 7, close: false, color: 6),
        Contact(id: "9", label: Demo.said("Света", "Lucy"), position: 8, close: false, color: 8),
    ]

    static let devices: [Device] = [
        Device(id: "d1", kind: "watchos", name: "Apple Watch", capabilities: ["receive", "send"],
               last_seen_at: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-300)),
               requested_capabilities: ["receive", "send"]),
        Device(id: "d2", kind: "lamp", name: Demo.said("Котик на полке", "Kitty on the shelf"), capabilities: ["receive"],
               last_seen_at: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-7200)),
               requested_capabilities: ["receive"], accept_anyone: true,
               quiet_hours: QuietHours(from: "23:00", to: "08:00", tz: TimeZone.current.identifier)),
        Device(id: "d3", kind: "custom", name: Demo.said("Кнопка на столе", "Button on the desk"), capabilities: ["send"], last_seen_at: nil),
    ]

    /// A board set up over Bluetooth that says what it is made of: a ring of
    /// LEDs, a buzzer, a button (DemoBoardLink.about).
    static func ring(id: String = "d4", name: String? = nil) -> Device {
        let about = try? JSONDecoder().decode(DeviceAbout.self, from: JSONSerialization.data(withJSONObject: DemoBoardLink.about))
        return Device(id: id, kind: "custom", name: name ?? Demo.said("Кольцо в прихожей", "Ring in the hall"),
                      capabilities: ["receive", "send"], last_seen_at: ISO8601DateFormatter().string(from: Date()),
                      requested_capabilities: ["receive", "send"], accept_anyone: true,
                      setup: "bluetooth", link: "server", tz: TimeZone.current.identifier, book: .close, online: true,
                      about: about, rev: "demo0",
                      values: ["ring": ["on": .bool(true), "color": .string("#E86A9A"), "brightness": .int(60),
                                        "effect": .string("heartbeat"), "idle": .string("off")],
                               "beep": ["on": .bool(false), "volume": .int(40), "melody": .string("short")],
                               "btn": ["press": .object(["anyone": .bool(true)]), "long_press": .object(["contact": .string("2")]),
                                       "double_press": .null, "confirm": .bool(true)]],
                      applied: "demo0")
    }

    /// A Bluetooth-only toy this phone talks for (ToyCenter.demoToyAbout).
    static func band(id: String = "d5", name: String? = nil) -> Device {
        let about = try? JSONDecoder().decode(DeviceAbout.self, from: JSONSerialization.data(withJSONObject: ToyCenter.demoToyAbout))
        return Device(id: id, kind: "toy", name: name ?? Demo.said("Браслет «Пульс»", "Pulse band"),
                      capabilities: ["receive"], last_seen_at: nil, requested_capabilities: ["receive"],
                      setup: "bluetooth", link: "phone", tz: TimeZone.current.identifier, book: .close,
                      about: about, rev: "demo0",
                      values: ["buzz": ["on": .bool(true), "strength": .int(60), "pattern": .string("heartbeat")],
                               "led": ["on": .bool(true), "color": .string("random")]],
                      applied: "demo0", battery: 64)
    }

    /// What signs in as the person: phones, computers, Telegram (each
    /// kind's card).
    static var apps: [Device] {
        let iso = ISO8601DateFormatter()
        func ago(_ seconds: TimeInterval) -> String { iso.string(from: Date().addingTimeInterval(-seconds)) }
        let quiet = QuietHours(from: "23:00", to: "08:00", tz: TimeZone.current.identifier)
        return [
            Device(id: Demo.ownID, kind: "ios", name: "iPhone 17 Pro", capabilities: ["receive"], last_seen_at: ago(0),
                   quiet_hours: quiet),
            Device(id: "a1", kind: "android", name: "Pixel 9", capabilities: ["receive"], last_seen_at: ago(60),
                   accept_anyone: true),
            Device(id: "a2", kind: "ios", name: "iPhone", capabilities: ["receive"], last_seen_at: ago(7200),
                   accept_anyone: true, quiet_hours: quiet,
                   paused_until: iso.string(from: Date().addingTimeInterval(4 * 3600))),
            Device(id: "a3", kind: "macos", name: "MacBook", capabilities: ["receive"], last_seen_at: ago(30),
                   accept_anyone: true, online: true),
            Device(id: "a4", kind: "windows", name: Demo.said("Рабочий ноутбук", "Work laptop"), capabilities: ["receive"],
                   last_seen_at: ago(86400), online: false),
            Device(id: "a5", kind: "linux", name: "ThinkPad", capabilities: [], last_seen_at: nil),
            Device(id: "a6", kind: "telegram", name: "Telegram", capabilities: ["receive"], last_seen_at: nil,
                   accept_anyone: true, blocked: true),
        ]
    }

    /// The device this iPhone is: «это устройство», no removal.
    static let ownID = "a0"

    /// A kind this app doesn't know yet: «Устройство».
    static let unknown = Device(id: "e1", kind: "speaker", name: Demo.said("Колонка на кухне", "Kitchen speaker"),
                                capabilities: ["receive"], last_seen_at: nil, requested_capabilities: ["receive"])

    /// The made-up devices with the two that say what they are made of.
    static var allDevices: [Device] { apps + devices + [ring(), band(), unknown] }

    @MainActor
    func apply(to model: AppModel) {
        let people = Demo.contacts
        switch name {
        case "signin":
            model.demoSet(signedIn: false, contacts: [])
        case "sent":
            // The glow starts a moment late, so the screenshot at 3 s catches
            // the emoji halfway up.
            model.demoSet(signedIn: true, contacts: people)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                model.send(people[1])
            }
        case "anyone":
            model.demoSet(signedIn: true, contacts: people)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                model.sendToAnyone()
            }
        case "anyoneSending":
            // On its way, with no answer.
            model.demoSet(signedIn: true, contacts: people)
            model.signalAnyone = AnyoneDemoServer(model).signal
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                model.sendToAnyone()
            }
        case "anyoneWait":
            // Sent from another device a minute ago.
            model.demoSet(signedIn: true, contacts: people)
            AnyoneDemoServer(model).limits(3540)
        case "empty":
            model.demoSet(signedIn: true, contacts: [])
        case "start":
            // The first person is in, the Love ID went out: one step left.
            model.demoSet(signedIn: true, contacts: [people[1]], starting: true, sharedLoveID: true)
        case "how":
            model.demoSet(signedIn: true, contacts: people)
            model.demoShowHowItWorks()
        case "paused":
            model.demoSet(signedIn: true, contacts: people, pausedUntil: .distantFuture)
        case "offHere":
            model.demoSet(signedIn: true, contacts: people, receiveHere: false)
        case "notifyOff":
            model.demoSet(signedIn: true, contacts: people, notificationsOff: true)
        case "hints", "hintsHidden":
            // Every hint at once but the notifications': quiet hours now, Bluetooth, a lamp gone quiet, Telegram blocked.
            let hhmm = DateFormatter()
            hhmm.dateFormat = "HH:mm"
            let quiet = QuietHours(from: hhmm.string(from: Date().addingTimeInterval(-3600)),
                                   to: hhmm.string(from: Date().addingTimeInterval(2 * 3600)), tz: TimeZone.current.identifier)
            let lost = Demo.allDevices.map { device -> Device in
                guard device.id == "d2" else { return device }
                var gone = device
                gone.online = false
                gone.last_seen_at = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-9 * 3600))
                return gone
            }
            model.demoSet(signedIn: true, contacts: people, devices: lost, quietHours: quiet, bluetoothOff: true)
            // The lamp's put away with its cross; the others stay.
            if name == "hintsHidden" { model.hideLost(model.lostToShow) }
        case "signal":
            model.demoSet(signedIn: true, contacts: people)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 400_000_000)
                model.showSignal()
            }
        case "notifyIntro":
            model.demoSet(signedIn: true, contacts: people)
            model.demoShowNotifyIntro()
        case "verify", "verifyOld":
            // «Проверь почту»: an email account made just now (with «Позже»), and one the server refused.
            model.demoSet(signedIn: true, contacts: people)
            model.demoShowVerify(made: name == "verify")
        case "book", "contact", "add", "choose":
            model.demoSet(signedIn: true, contacts: people, tab: .book)
        case "toys", "board", "pair":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.allDevices, tab: .toys)
        case "sample":
            // A tester's walk (SampleView): the board and the toy are still
            // to be connected.
            model.demoSet(signedIn: true, contacts: people, devices: Demo.devices, tab: .toys)
        case "connect", "nearby", "confirmBoard", "wifi", "connected", "toyNotice":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.allDevices, tab: .toys)
            model.connecting = AppModel.Connecting(demoStep: name)
        case "deviceParts", "light", "button":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.allDevices, tab: .toys)
            model.toysPath = ["d4"] + (name == "light" ? [DeviceCard.part("d4", "ring")] : name == "button" ? [DeviceCard.part("d4", "btn")] : [])
        case "lightNight":
            // The night light is on, in a color that is none of the twelve;
            // the ring has an effect of its own, in its own colors.
            var ring = Demo.ring()
            ring.about?.parts[0].effects?.append("campfire")
            ring.about?.parts[0].effectInfo = ["campfire": EffectInfo(name: Demo.said("Костёр", "Campfire"), color: false)]
            ring.values?["ring"]?["idle"] = .object(["color": .string("#2040FF"), "brightness": .int(35)])
            model.demoSet(signedIn: true, contacts: people, devices: [ring], tab: .toys)
            model.toysPath = ["d4", DeviceCard.part("d4", "ring")]
        case "toy":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.allDevices, tab: .toys)
            model.toysPath = ["d5"]
        case "devicePhone", "devicePaused", "deviceComputer", "deviceTelegram", "deviceWatch", "deviceUnknown", "deviceOwn":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.allDevices, tab: .toys)
            let ids = ["devicePhone": "a1", "devicePaused": "a2", "deviceComputer": "a3", "deviceTelegram": "a6",
                       "deviceWatch": "d1", "deviceUnknown": "e1", "deviceOwn": Demo.ownID]
            model.toysPath = [ids[name] ?? "d1"]
        case "device", "deviceWho", "deviceDoes":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.devices, tab: .toys)
            model.toysPath = ["d2"] + (name == "deviceWho" ? [DeviceCard.who("d2")] : name == "deviceDoes" ? [DeviceCard.does("d2")] : [])
        case "deviceBoard":
            model.demoSet(signedIn: true, contacts: people, devices: Demo.devices, tab: .toys)
            model.toysPath = ["d3"]
        case "settings", "settingsAccount", "settingsWho", "notifyLook":
            let quiet = name == "settingsWho" ? QuietHours(from: "23:00", to: "08:00", tz: TimeZone.current.identifier) : nil
            model.demoSet(signedIn: true, contacts: people, tab: .settings, quietHours: quiet)
            model.notifyLook = .many
            model.notifyWords = false
            model.settingsPath = name == "settingsWho" ? [.who] : name == "notifyLook" ? [.look]
                : name == "settingsAccount" ? [.account] : []
        default:
            model.demoSet(signedIn: true, contacts: people)
        }
    }
}

/// The server's side of «Кому-нибудь» for a UI test (`LA_ANYONE=1`): it
/// answers and says `limits` when the test taps its buttons, so that they
/// come in the order the test wants.
@MainActor
final class AnyoneDemoServer: ObservableObject {
    /// Requests that came, ever.
    @Published private(set) var requests = 0
    private unowned let model: AppModel
    /// The app's socket was opened before any send.
    private let openedAt = AnyoneWait.now()
    private var answer: CheckedContinuation<Void, Error>?

    init(_ model: AppModel) {
        self.model = model
    }

    static var isOn: Bool { ProcessInfo.processInfo.environment["LA_ANYONE"] == "1" }

    func signal() async throws {
        requests += 1
        try await withCheckedThrowingContinuation { answer = $0 }
    }

    func limits(_ seconds: Int) {
        model.stream.handle("{\"type\":\"limits\",\"anyone_in\":\(seconds)}", openedAt: openedAt)
    }

    func reply(_ result: Result<Void, Error>) {
        answer?.resume(with: result)
        answer = nil
    }
}

/// Its buttons over the app, above the tab bar: at the top the simulator's
/// own notifications would take their taps. Under them, how many requests
/// came and what the last glow said, which a slow test would miss on screen.
struct AnyoneDemoButtons: View {
    @StateObject private var server: AnyoneDemoServer
    @ObservedObject private var model: AppModel
    @State private var went = ""

    init(model: AppModel) {
        self.model = model
        _server = StateObject(wrappedValue: AnyoneDemoServer(model))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                say("202") { server.reply(.success(())) }
                say("429") { server.reply(.failure(APIError.limited(25 * 60))) }
                say("lost") { server.reply(.failure(APIError.network)) }
                ForEach([0, 8, 65, 1800, 3600], id: \.self) { seconds in
                    say("limits \(seconds)", "\(seconds)s") { server.limits(seconds) }
                }
            }
            HStack {
                Text(String(server.requests)).accessibilityIdentifier("requests")
                Text("went: \(went)").accessibilityIdentifier("went")
            }
        }
        .font(.system(size: 11))
        .padding(.bottom, 90)
        .onAppear { model.signalAnyone = server.signal }
        .onChange(of: model.outgoing) { _, out in
            if let out { went = out.text }
        }
    }

    private func say(_ what: String, _ title: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // All of it takes a tap, not the small letters alone.
            Text(title ?? what)
                .frame(minWidth: 38, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("server \(what)")
    }
}
