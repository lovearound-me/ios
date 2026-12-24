import AuthenticationServices
import SwiftUI
import UIKit

/// What the iPhone shows and does: the account, the book, the devices,
/// signals out and in. The logic is the Mac app's (mac/Sources/Needed/AppModel.swift).
@MainActor
final class AppModel: ObservableObject {
    enum Tab: Hashable {
        case hearts, book, toys, settings
    }

    enum PauseLength {
        case hour, untilMorning, untilResumed
    }

    /// The add sheet, opened by «+» or by a lovearound://add link.
    struct Adding: Identifiable {
        let id = UUID()
        var invite: String
    }

    /// The «Подключить устройство» sheet; with a device, it is set up again
    /// over Bluetooth (a new Wi-Fi, a new place) and keeps its name and values.
    struct Connecting: Identifiable {
        let id = UUID()
        var again: Device?
        /// A demo opens one of its screens.
        var demoStep: String?
    }

    /// «Отключить» of a Bluetooth-only toy went through: what is left to do
    /// by hand, since iOS lets no app unpair.
    struct ToyGone: Identifiable {
        let id = UUID()
        let name: String
        /// The toy was near and heard `forget`.
        let heard: Bool
    }

    /// The pairing sheet, opened by «Подключить по коду» or by the QR on a
    /// watch or a lamp (lovearound.me/login/devices#482913), digits filled in.
    struct Pairing: Identifiable {
        let id = UUID()
        var code: String
    }

    /// A line over the tab bar for a moment: what failed, or «Скопировано».
    struct Toast: Equatable {
        let text: String
        var failed = false
    }

    /// A signal just went: the app's edges glow in the person's color and
    /// emoji float up, as on the Mac. Stars for «Кому-нибудь на свете».
    struct Outgoing: Equatable {
        let id = UUID()
        let color: Color
        let stars: Bool
        let seed: Int
        /// For VoiceOver and the tests: «Аня — улетело ♥».
        let text: String
    }

    /// The circle for «Кому-нибудь на свете» in `justSent`.
    static let anyoneID = "anyone"
    /// The switch: true holds every email account whose address isn't
    /// confirmed at «Проверь почту» without «Позже». Off, only the server's
    /// 403 email_not_verified does; a new account sees the screen with «Позже».
    static let appRequiresVerify = false
    /// «Рядом» holds 12 at most: the server refuses a 13th.
    static let maxClose = 12

    let auth = Auth()
    let api: API
    let stream: Stream
    let demo: Demo?
    /// Bluetooth: the nearby search and the toys this phone talks for.
    let toys: ToyCenter

    @Published private(set) var signedIn = false
    @Published private(set) var email: String?
    @Published private(set) var provider: String?
    /// «Проверь почту» is up: after the server's 403 email_not_verified (or,
    /// with appRequiresVerify, for any email account whose address isn't
    /// confirmed) nothing else goes on until the link is pressed; right after
    /// making an account, with «Позже» (verifyCanWait).
    @Published private(set) var verifying = false
    /// The screen has «Позже»: the app goes on behind it.
    @Published private(set) var verifyCanWait = false
    /// The account was made just now: the screen says the email went out.
    @Published private(set) var verifyMade = false
    /// When the last email with the link went from here: one a minute at most.
    @Published private(set) var verifySentAt = Date.distantPast
    @Published private(set) var inviteURL: String? { didSet { keepForNextStart() } }
    @Published private(set) var contacts: [Contact] = [] {
        didSet {
            keepForNextStart()
            if contacts != oldValue { writeContactsToToys() }
        }
    }
    @Published private(set) var loaded = false
    /// Set outside this file only by DeviceModel.swift.
    @Published var devices: [Device] = [] {
        didSet {
            keepForNextStart()
            // A book changed: its toy's list follows (sent only if it differs).
            writeContactsToToys()
        }
    }
    @Published private var hiddenLost: HiddenLost
    /// Out of touch, and not put away by hand: what «Нет связи с …» on the
    /// home screen says.
    var lostToShow: [Device] {
        Hints.lost(devices).filter { device in
            Kinds.date(device.last_seen_at).map { !hiddenLost.hides(device.id, seen: $0) } ?? true
        }
    }
    /// The cross or a swipe on that banner: every device it named.
    func hideLost(_ lost: [Device]) {
        hiddenLost.hide(lost.compactMap { device in Kinds.date(device.last_seen_at).map { (id: device.id, seen: $0) } })
    }
    @Published private(set) var devicesLoaded = false
    @Published private(set) var devicesProblem: String?
    /// The device cards open in «Устройства», by id (a demo opens one itself).
    @Published var toysPath: [String] = []

    /// A device's card, from a hint on the home screen.
    func openDevice(_ id: String) {
        tab = .toys
        toysPath = [id]
    }
    /// The pages open in «Настройки».
    @Published var settingsPath: [SettingsPage] = []

    @Published var tab: Tab = .hearts
    @Published var adding: Adding?
    @Published var pairing: Pairing?
    @Published var connecting: Connecting?
    @Published var toyGone: ToyGone?
    /// «＋» among the circles: who of the book goes into «Рядом».
    @Published var choosingClose = false
    /// «Новый человек по ссылке» in that sheet: the add sheet comes once it closes.
    var addByLinkNext = false
    @Published private(set) var toast: Toast?
    @Published private(set) var outgoing: Outgoing?
    /// The circle that just sent, filled for a moment.
    @Published private(set) var justSent: String?
    /// Why the sign-in failed, under its buttons.
    @Published var signInProblem: String?
    @Published var busy = false
    /// Before iOS asks about notifications: what they are for, once after
    /// signing in.
    @Published private(set) var notifyIntro = false
    /// «Как это работает», once after the first sign-in on this iPhone
    /// (HowItWorksView); Настройки keep it for later.
    @Published private(set) var howItWorks = false
    /// «С чего начать» on the home screen: from an empty book until the
    /// first heart to someone in it.
    @Published private(set) var starting: Bool { didSet { defaults.set(starting, forKey: "starting") } }
    /// Its first step: the Love ID was handed to the share sheet.
    @Published private(set) var sharedLoveID: Bool { didSet { defaults.set(sharedLoveID, forKey: "sharedLoveID") } }
    /// The server has been out of reach for a few seconds: signals don't come.
    @Published private(set) var offline = false

    // An incoming signal
    @Published private(set) var incoming = false
    @Published private(set) var signalSeed = 0

    /// The screen edges glow in it when a signal comes; stays on this phone.
    @Published var myColor: Int {
        didSet {
            defaults.set(myColor, forKey: "myColor")
            if demo == nil { WidgetData.myColor = myColor }
        }
    }
    /// Off: this iPhone keeps no stream open, so nothing glows here; the
    /// account's other devices get signals as before. Stays on this phone.
    @Published var receiveHere: Bool {
        didSet {
            defaults.set(receiveHere, forKey: "receiveHere")
            guard demo == nil, signedIn else { return }
            if receiveHere {
                stream.start()
            } else {
                stream.stop()
                goingOffline?.cancel()
                offline = false
            }
            syncPush()
        }
    }
    /// Take signals from «Кому-нибудь на свете» too: the server asks the stream.
    /// Off until the person turns it on in «Кто может достучаться».
    @Published var acceptAnyone: Bool {
        didSet {
            defaults.set(acceptAnyone, forKey: "acceptAnyone")
            stream.anyone = acceptAnyone
            stream.restart()
            syncPush()
        }
    }
    /// The hour between signals to anyone.
    @Published private(set) var anyoneWait: AnyoneWait
    /// One to anyone is on its way: no answer from the server yet.
    @Published private(set) var sendingAnyone = false
    /// The request of «Кому-нибудь»; a demo answers it itself.
    var signalAnyone: @MainActor () async throws -> Void
    private var anyoneSend: Task<Void, Never>?
    @Published private(set) var pausedUntil: Date? {
        didSet {
            defaults.set(pausedUntil, forKey: "pausedUntil")
            syncPush()
        }
    }
    /// A daily window when this iPhone neither glows nor notifies, and
    /// nothing comes later. Stays on this phone; the server gets it for the
    /// notifications. Its other devices have their own.
    @Published var quietHours: QuietHours? {
        didSet {
            defaults.set(quietHours.flatMap { try? JSONEncoder().encode($0) }, forKey: "quietHours")
            syncPush()
        }
    }
    /// How a heart's notification reads; the notification extension reads it.
    @Published var notifyLook: NotifyLook { didSet { if demo == nil { NotifyLook.current = notifyLook } } }
    /// «Со словами»: «Кто-то думает о тебе» after the emoji.
    @Published var notifyWords: Bool { didSet { if demo == nil { NotifyLook.withWords = notifyWords } } }
    /// «Вибрация»: the ordinary buzz of a heart while the app is open; off
    /// also silences the notification (the notification extension reads it).
    @Published var vibrates: Bool { didSet { if demo == nil { NotifyLook.vibrates = vibrates } } }
    /// When each contact last got a signal from here: the book puts them first.
    private var lastSent: [String: Date] { didSet { defaults.set(lastSent, forKey: "lastSent") } }

    /// A demo run (`--demo`) keeps its own, emptied at each launch: tests
    /// and screenshots on a signed-in phone leave its settings alone.
    let defaults: UserDefaults
    private var appleNonce = ""
    private var pendingAdd: String?
    private var pendingPair: String?
    private var toastGeneration = 0
    private var outgoingGeneration = 0
    private var goingOffline: Task<Void, Never>?
    private var saving: Task<Void, Never>?
    private var reorderSave: Task<Void, Never>?
    private var cacheSave: Task<Void, Never>?
    let push = Push.shared
    private var pushSync: Task<Void, Never>?
    /// What the server last took for this iPhone's notifications (`PUT /v1/push`).
    private var pushSent: [String: String]?
    /// What this iPhone's own device last had on the server: its switches
    /// (kept, so a change made here and not sent yet is told from one made
    /// in another app), and the push token given to it.
    private var deviceSent: [String: String]? {
        get { defaults.dictionary(forKey: "ownDeviceSent") as? [String: String] }
        set { defaults.set(newValue, forKey: "ownDeviceSent") }
    }
    private var deviceTokenSent: String?
    /// When this run made the device: a list asked for before then can't have it.
    private var deviceMadeAt = Date.distantPast
    /// The account has too many devices: the old way until the next launch.
    private var cannotMakeDevice = false
    // Device values on their way to the server (DeviceModel.swift), and the
    // wait before sending.
    var unsaved = UnsavedValues()
    let nightLights: NightLights
    var valueWaits: [String: Task<Void, Never>] = [:]
    /// When a heart last went to the toys: the socket and the notification
    /// both come for one heart.
    var lastToyHeart = Date.distantPast
    /// The contacts message each toy last got, so it is sent only on a change.
    var toyContacts: [String: Data] = [:]
    var demoRevision = 0

    /// The made-up account a tester without hardware walks (`SampleView`):
    /// a second model next to the real one, which it never touches.
    let isSample: Bool

    /// «Посмотреть на примере» is offered in TestFlight and debug builds
    /// only, never in the App Store's: there it is a decision still to make.
    var offersSample: Bool {
        guard Build.isTest, !isSample else { return false }
        // Not on the demo screens, where it would get into the screenshots,
        // unless a test asks for it.
        return demo == nil || ProcessInfo.processInfo.environment["LA_SAMPLE"] == "1"
    }

    init(sample: Bool = false) {
        api = API(auth: auth)
        stream = Stream(auth: auth)
        isSample = sample
        demo = sample ? Demo(name: "sample") : Demo.fromArguments()
        if demo != nil, let scratch = UserDefaults(suiteName: "me.lovearound.demo") {
            scratch.removePersistentDomain(forName: "me.lovearound.demo")
            defaults = scratch
        } else {
            defaults = .standard
        }
        toys = ToyCenter(defaults: defaults)
        toys.demo = demo != nil
        myColor = defaults.object(forKey: "myColor") as? Int ?? 1
        receiveHere = defaults.object(forKey: "receiveHere") as? Bool ?? true
        acceptAnyone = defaults.object(forKey: "acceptAnyone") as? Bool ?? false
        anyoneWait = AnyoneWait(defaults: defaults)
        hiddenLost = HiddenLost(defaults: defaults)
        nightLights = NightLights(defaults: defaults)
        if demo == nil {
            signalAnyone = { [api] in try await api.signalAnyone() }
        } else {
            signalAnyone = {}
        }
        pausedUntil = defaults.object(forKey: "pausedUntil") as? Date
        quietHours = (defaults.data(forKey: "quietHours")).flatMap { try? JSONDecoder().decode(QuietHours.self, from: $0) }
        notifyLook = NotifyLook.current
        notifyWords = NotifyLook.withWords
        vibrates = NotifyLook.vibrates
        lastSent = defaults.dictionary(forKey: "lastSent") as? [String: Date] ?? [:]
        starting = defaults.bool(forKey: "starting")
        sharedLoveID = defaults.bool(forKey: "sharedLoveID")

        stream.anyone = acceptAnyone
        stream.onSignal = { [weak self] in self?.receive() }
        stream.onLimits = { [weak self] seconds, openedAt in self?.anyoneWait.told(seconds, openedAt: openedAt) }
        // For the widgets, from before they were there.
        if demo == nil { WidgetData.myColor = myColor }
        stream.onAuthLost = { [weak self] in self?.signOut() }
        api.onNotVerified = { [weak self] in self?.requireVerify() }
        verifySentAt = defaults.object(forKey: "verifySentAt") as? Date ?? .distantPast
        stream.onOnline = { [weak self] up in self?.connectionChanged(up) }
        stream.onDevicesSync = { [weak self] in
            Task { await self?.loadDevices() }
        }
        listenToToys()
        stream.onSync = { [weak self] in
            Task {
                // Not halfway through saving a new order: that would show it half-applied.
                await self?.saving?.value
                await self?.reload()
            }
        }

        if let demo {
            demo.apply(to: self)
        } else {
            if let session = auth.session {
                signedIn = true
                email = session.email
                // Not confirmed at the last look: the screen at once, no book behind it.
                verifying = defaults.bool(forKey: "verifyNeeded")
                drawLastSeen()
            }
            toys.start()
            push.onHeart = { [weak self] in self?.receive() }
            push.onToken = { [weak self] in self?.syncPush() }
            push.onTap = { [weak self] in self?.tapped() }
        }
    }

    // MARK: In front and behind

    /// The app came to the front: iOS keeps no socket behind, so connect again.
    func becameActive() {
        guard demo == nil, signedIn else { return }
        // Back from the email, maybe confirmed: a quiet look, and nothing else till then.
        if verifying {
            Task { await checkVerified(quiet: true) }
            if !verifyCanWait { return }
        }
        if let until = pausedUntil, until <= Date() { pausedUntil = nil }
        if receiveHere { stream.start() }
        Task { await reload() }
        Task { await refreshPush() }
        // Their values, and whether they are online, change behind the app's
        // back; so may this iPhone's own switches, from another app.
        if devicesLoaded || ownDeviceID != nil { Task { await loadDevices() } }
    }

    func wentToBackground() {
        guard demo == nil else { return }
        stream.stop()
        goingOffline?.cancel()
        offline = false
    }

    func reload() async {
        guard demo == nil, signedIn else { return }
        do {
            let me = try await api.me()
            inviteURL = me.invite_url
            contacts = try await api.contacts()
            if contacts.isEmpty && !starting { starting = true }
            loaded = true
            keepForNextStart()
            provider = auth.provider
            // An account made before the check, opened in this version for the first time.
            if Self.appRequiresVerify && provider == "password" && !auth.verified { requireVerify() }
        } catch let error as AuthError where error.endsSession {
            signOut()
        } catch let error as APIError where error.notVerified {
            // «Проверь почту» is up already (api.onNotVerified): no other word.
        } catch {
            if !loaded { show(tr("Нет связи с сервером. Попробуем ещё раз чуть позже."), failed: true) }
        }
    }

    private func connectionChanged(_ up: Bool) {
        goingOffline?.cancel()
        if up {
            offline = false
        } else {
            goingOffline = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if !Task.isCancelled { offline = true }
            }
        }
    }

    // MARK: Signals out

    func send(_ contact: Contact) {
        lastSent[contact.id] = Date()
        if starting { starting = false }
        sent(contact.id, Palette.color(contact.color), tr("{name} — улетело ♥", ["name": contact.label])) { api in
            try await api.signal(contact.id)
        }
    }

    /// One random person who takes them, once an hour. The server spends the
    /// hour on the try even with nobody online, so «улетело» is all the
    /// sender ever learns, and only once the server took it: another device
    /// may have spent the hour. Until then the circle shows it is on its way.
    func sendToAnyone() {
        guard !sendingAnyone, anyoneWait.minutes() == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        sendingAnyone = true
        let startedAt = AnyoneWait.now()
        anyoneSend = Task {
            // What `limits` says meanwhile goes into anyoneWait by itself; a
            // failure leaves that as it is. Cancelled: signed out, so the
            // answer is nobody's.
            do {
                try await signalAnyone()
                guard !Task.isCancelled else { return }
                sendingAnyone = false
                anyoneWait.accepted(startedAt: startedAt)
                justSent = Self.anyoneID
                glow(Outgoing(color: Theme.star, stars: true, seed: Int.random(in: 0..<1000),
                              text: tr("Кому-нибудь на свете — улетело ✨")))
            } catch {
                guard !Task.isCancelled else { return }
                sendingAnyone = false
                if let error = error as? AuthError, error.endsSession {
                    signOut()
                } else if case APIError.limited(let seconds) = error {
                    // Sent from another device this hour: the server says how long is left.
                    anyoneWait.refused(seconds)
                    show(tr("Кому-нибудь на свете уже улетело в этот час."))
                } else {
                    failedToSend()
                }
            }
        }
    }

    private func sent(_ id: String, _ color: Color, _ text: String, _ call: @escaping (API) async throws -> Void) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        justSent = id
        glow(Outgoing(color: color, stars: false, seed: Int.random(in: 0..<1000), text: text))
        guard demo == nil else { return }
        Task {
            do {
                try await call(api)
            } catch let error as AuthError where error.endsSession {
                justSent = nil
                signOut()
            } catch {
                justSent = nil
                failedToSend()
            }
        }
    }

    private func failedToSend() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        show(tr("Не улетело, проверь интернет"), failed: true)
    }

    /// The glow and the emoji for a signal that went; a new one starts over.
    func glow(_ out: Outgoing) {
        outgoingGeneration += 1
        let generation = outgoingGeneration
        outgoing = out
        UIAccessibility.post(notification: .announcement, argument: out.text)
        Task {
            try? await Task.sleep(nanoseconds: SendGlow.seconds)
            guard generation == outgoingGeneration else { return }
            outgoing = nil
            justSent = nil
        }
    }

    func show(_ text: String, failed: Bool = false) {
        toastGeneration += 1
        let generation = toastGeneration
        toast = Toast(text: text, failed: failed)
        Task {
            try? await Task.sleep(nanoseconds: failed ? 4_000_000_000 : 2_500_000_000)
            guard generation == toastGeneration else { return }
            toast = nil
        }
    }

    // MARK: Signals in

    /// From the stream, or a notification while the app is in front; both
    /// come for one heart, so a second one while it glows is the same heart.
    private func receive() {
        heartForToys()
        // Not shown, and not kept for later: a signal is about the moment.
        guard receiveHere, !isPaused, !isQuiet, !incoming else { return }
        showSignal()
    }

    /// A heart's notification was tapped: the app opens glowing.
    private func tapped() {
        guard signedIn, !incoming else { return }
        Task {
            // Once the app is on screen, not under the launch.
            try? await Task.sleep(nanoseconds: 400_000_000)
            showSignal()
        }
    }

    /// The glowing edges, the hearts, a buzz in the hand («Вибрация»).
    func showSignal() {
        signalSeed = Int.random(in: 0..<1000)
        incoming = true
        if vibrates { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        let seed = signalSeed
        Task {
            try? await Task.sleep(nanoseconds: 5_500_000_000)
            if signalSeed == seed { incoming = false }
        }
    }

    func dismissSignal() {
        incoming = false
    }

    // MARK: Pause

    var isPaused: Bool {
        guard let pausedUntil else { return false }
        return pausedUntil > Date()
    }

    var pauseText: String {
        guard let pausedUntil, isPaused else { return "" }
        if pausedUntil == .distantFuture { return tr("Пауза, пока не снимешь") }
        let time = pausedUntil.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(pausedUntil) ? tr("Пауза до {time}", ["time": time]) : tr("Пауза до завтра, {time}", ["time": time])
    }

    func pause(_ length: PauseLength) {
        switch length {
        case .hour:
            pausedUntil = Date().addingTimeInterval(3600)
        case .untilMorning:
            let calendar = Calendar.current
            let today8 = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: Date())!
            pausedUntil = today8 > Date() ? today8 : calendar.date(byAdding: .day, value: 1, to: today8)!
        case .untilResumed:
            pausedUntil = .distantFuture
        }
    }

    func resume() {
        pausedUntil = nil
    }

    var isQuiet: Bool {
        quietHours?.contains(Date()) == true
    }

    /// Made-up screens only: Bluetooth off for the hint (HomeView's BluetoothBanner).
    @Published private(set) var demoBluetoothOff = false

    // MARK: Notifications

    /// What iOS allows, then the token. iOS asks only once, so first a
    /// screen of ours says what the notifications are for (NotifyIntroView);
    /// «Не сейчас» there leaves the question to Настройки → «Уведомление».
    func refreshPush() async {
        guard demo == nil, signedIn else { return }
        await push.refresh()
        if push.status == .notDetermined && receiveHere && !defaults.bool(forKey: "notifyIntroSeen") {
            notifyIntro = true
        }
        syncPush()
    }

    /// Takes hearts, but iOS keeps their notifications back: the banner on
    /// the home screen. Not yet asked counts once our intro was closed.
    var notificationsOff: Bool {
        if demo != nil { return demoNotificationsOff }
        guard signedIn, receiveHere, !notifyIntro else { return false }
        switch push.status {
        case .denied: return true
        case .notDetermined: return defaults.bool(forKey: "notifyIntroSeen")
        default: return push.hidden
        }
    }
    @Published private(set) var demoNotificationsOff = false

    /// The banner's «Включить»: iOS's question while it was never put,
    /// otherwise the app's page in the Settings app.
    func turnOnNotifications() async {
        if push.status == .notDetermined {
            await askForNotifications()
        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            await UIApplication.shared.open(url)
        }
    }

    func askForNotifications() async {
        closeNotifyIntro()
        guard demo == nil else { return }
        await push.ask()
        syncPush()
    }

    func closeNotifyIntro() {
        if demo == nil { defaults.set(true, forKey: "notifyIntroSeen") }
        notifyIntro = false
    }

    // MARK: The first minutes

    func closeHowItWorks() {
        if demo == nil { defaults.set(true, forKey: "howItWorksSeen") }
        howItWorks = false
    }

    /// «Мой Love ID» of «С чего начать» opened the share sheet. Whether the
    /// link went anywhere iOS doesn't say, and the step isn't an exam.
    func openedShare() {
        if !sharedLoveID { sharedLoveID = true }
    }

    /// «С чего начать» is on the home screen: nobody in the book yet, or
    /// somebody is, and no heart has gone to them from here.
    var showsStart: Bool {
        loaded && (contacts.isEmpty || starting)
    }

    /// Tells the server where and when this iPhone takes notifications, or
    /// that it takes none. After a moment, so a turned wheel sends once.
    /// Through this iPhone's own device (`ios`) once there is one; the old
    /// `PUT /v1/push` only while the account can't take another device.
    func syncPush() {
        guard demo == nil, signedIn, let token = push.token else { return }
        pushSync?.cancel()
        pushSync = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            if await syncDevice(token) { return }
            await syncOldPush(token)
        }
    }

    // MARK: This iPhone as a device

    /// The device this iPhone is in the account, remembered with the
    /// account it was made for.
    var ownDeviceID: String? {
        guard let own = defaults.dictionary(forKey: "ownDevice") as? [String: String],
              let uid = demo != nil ? "demo" : auth.session?.uid, own["uid"] == uid else { return nil }
        return own["id"]
    }

    func rememberOwnDevice(_ id: String?) {
        let uid = demo != nil ? "demo" : auth.session?.uid
        if let id, let uid {
            defaults.set(["uid": uid, "id": id], forKey: "ownDevice")
        } else {
            defaults.removeObject(forKey: "ownDevice")
        }
        deviceSent = nil
        deviceTokenSent = nil
    }

    /// The four switches the server keeps for this iPhone, as compared.
    private static func deviceState(receive: Bool, anyone: Bool, quiet: QuietHours?, paused: Date?) -> [String: String] {
        let pause = paused.map { $0.timeIntervalSinceNow > 365 * 86400 ? "forever" : String(Int($0.timeIntervalSince1970)) } ?? ""
        return ["receive": receive ? "1" : "0", "anyone": anyone ? "1" : "0", "paused": pause,
                "quiet": quiet.map { "\($0.from)-\($0.to)-\($0.tz)" } ?? ""]
    }

    private var localDeviceState: [String: String] {
        Self.deviceState(receive: receiveHere, anyone: acceptAnyone, quiet: quietHours, paused: isPaused ? pausedUntil : nil)
    }

    /// Makes the device if there is none, gives it the token, sends the
    /// switches that changed. False when there is no device to use: the old
    /// way, now.
    private func syncDevice(_ token: String, again: Bool = true) async -> Bool {
        var id = ownDeviceID
        if id == nil {
            guard !cannotMakeDevice else { return false }
            do {
                let device = try await api.makePhone(name: UIDevice.current.name)
                rememberOwnDevice(device.id)
                deviceMadeAt = Date()
                id = device.id
                if devicesLoaded { replace(device) }
            } catch let error as AuthError where error.endsSession {
                signOut()
                return true
            } catch let error as APIError where error.status == 409 {
                // Too many devices: as before, and again at the next launch.
                cannotMakeDevice = true
                return false
            } catch {
                // Tried again at the next sync.
                return false
            }
        }
        guard let id else { return false }
        do {
            if deviceTokenSent != token {
                try await api.putDevicePush(id, token: token, sandbox: Push.sandbox)
                deviceTokenSent = token
                defaults.set(token, forKey: "pushToken")
            }
            let state = localDeviceState
            if state != deviceSent {
                let updated = try await api.updateDevice(id, DeviceChange(
                    capabilities: receiveHere ? ["receive"] : [], acceptAnyone: acceptAnyone,
                    quietHours: .some(quietHours), pausedUntil: .some(isPaused ? pausedUntil : nil)))
                deviceSent = state
                if devicesLoaded { replace(updated) }
            }
        } catch let error as AuthError where error.endsSession {
            signOut()
        } catch let error as APIError where error.status == 404 && again {
            // Removed from another app: made again, with what is set here.
            rememberOwnDevice(nil)
            devices.removeAll { $0.id == id }
            return await syncDevice(token, again: false)
        } catch APIError.limited(let seconds) {
            show(APIError.tooMany(seconds), failed: true)
        } catch {
            // Tried again when the app next comes to the front.
        }
        return true
    }

    /// The server is right about this iPhone's switches: another app may
    /// have changed them. Not while a change made here is on its way.
    func mirrorOwnDevice() {
        guard let id = ownDeviceID, devicesLoaded, demo == nil else { return }
        guard let own = devices.first(where: { $0.id == id }) else {
            // Taken off the list in another app: it comes back.
            guard Date().timeIntervalSince(deviceMadeAt) > 30 else { return }
            rememberOwnDevice(nil)
            syncPush()
            return
        }
        // None yet: the device was just made, and its first PATCH (all four,
        // «от кого угодно» too: a new device lists it off) hasn't landed.
        guard let sent = deviceSent, sent == localDeviceState else { return }
        var paused = own.pausedTill()
        if let till = paused, till.timeIntervalSinceNow > 365 * 86400 { paused = .distantFuture }
        let anyone = own.accept_anyone ?? false
        // Set first: the switches below then see nothing to send.
        deviceSent = Self.deviceState(receive: own.receives, anyone: anyone, quiet: own.quiet_hours, paused: paused)
        if receiveHere != own.receives { receiveHere = own.receives }
        if acceptAnyone != anyone { acceptAnyone = anyone }
        if quietHours != own.quiet_hours { quietHours = own.quiet_hours }
        if (isPaused ? pausedUntil : nil) != paused { pausedUntil = paused }
    }

    /// The old way: `PUT /v1/push` with the switches, `DELETE` when off.
    private func syncOldPush(_ token: String) async {
        let state = pushState(token)
        guard state != pushSent else { return }
        do {
            // A new token (the app reinstalled, a build from the other
            // environment): the old one goes, or it would get the same hearts.
            if let old = defaults.string(forKey: "pushToken"), old != token {
                try? await api.deletePush(token: old)
            }
            defaults.set(token, forKey: "pushToken")
            if receiveHere {
                try await api.putPush(token: token, sandbox: Push.sandbox, anyone: acceptAnyone,
                                      pausedUntil: isPaused ? pausedUntil : nil, quietHours: quietHours)
            } else {
                try await api.deletePush(token: token)
            }
            pushSent = state
        } catch {
            // Tried again when the app next comes to the front.
        }
    }

    private func pushState(_ token: String) -> [String: String] {
        guard receiveHere else { return ["token": token, "off": "1"] }
        return ["token": token, "anyone": acceptAnyone ? "1" : "0",
                "paused": isPaused ? (pausedUntil?.timeIntervalSince1970).map { String($0) } ?? "" : "",
                "quiet": quietHours.map { "\($0.from)-\($0.to)-\($0.tz)" } ?? ""]
    }

    // MARK: The book

    /// The circles, in the order set by hand.
    var closeContacts: [Contact] {
        contacts.filter(\.isClose)
    }

    /// Everyone else, the most recently signalled first, then by name.
    var otherContacts: [Contact] {
        contacts.filter { !$0.isClose }.sorted { a, b in
            let (ta, tb) = (lastSent[a.id] ?? .distantPast, lastSent[b.id] ?? .distantPast)
            return ta != tb ? ta > tb : a.label.localizedStandardCompare(b.label) == .orderedAscending
        }
    }

    /// The home screen's circles: the close ones, or, with nobody close yet,
    /// the first of the book.
    var homeCircles: [Contact] {
        let close = closeContacts
        return close.isEmpty ? Array(otherContacts.prefix(9)) : close
    }

    var closeFull: Bool {
        closeContacts.count >= Self.maxClose
    }

    /// For a new contact, as the server picks: a color nobody in the book has
    /// yet, at random; any one once all are taken.
    var freeColor: Int {
        let used = Set(contacts.compactMap(\.color))
        let free = Palette.all.indices.filter { !used.contains($0) }
        return (free.isEmpty ? Array(Palette.all.indices) : free).randomElement() ?? 0
    }

    func addContact(code: String, label: String, color: Int, close: Bool) async throws {
        if demo != nil {
            contacts.append(Contact(id: UUID().uuidString, label: label, position: contacts.count,
                                    close: close, color: color, invite_url: "https://lovearound.me/i/\(code)"))
            return
        }
        var contact = try await api.addContact(code: code, label: label, close: close, color: color)
        contact.color = contact.color ?? color
        contacts.append(contact)
    }

    func updateContact(_ contact: Contact, label: String, color: Int, close: Bool) async throws {
        let colorChanged = color != (contact.color ?? 0)
        if demo == nil, label != contact.label || close != contact.isClose || colorChanged {
            try await api.updateContact(contact.id,
                                        label: label != contact.label ? label : nil,
                                        close: close != contact.isClose ? close : nil,
                                        color: colorChanged ? color : nil)
        }
        if let index = contacts.firstIndex(where: { $0.id == contact.id }) {
            contacts[index].label = label
            contacts[index].close = close
            contacts[index].color = color
        }
    }

    func remove(_ contact: Contact) async throws {
        if demo == nil {
            try await api.deleteContact(contact.id)
        }
        contacts.removeAll { $0.id == contact.id }
        lastSent[contact.id] = nil
    }

    /// Into «Рядом» or out of it: shown at once, saved behind.
    func setClose(_ contact: Contact, _ close: Bool) {
        guard let index = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        if close && closeFull {
            show(tr("Рядом уже 12 человек: сначала убери кого-нибудь."), failed: true)
            return
        }
        contacts[index].close = close
        guard demo == nil else { return }
        let previous = saving
        saving = Task {
            await previous?.value
            do {
                try await api.updateContact(contact.id, close: close)
            } catch {
                show((error as? APIError)?.tooManyClose == true ? error.localizedDescription : tr("Не получилось сохранить"), failed: true)
                await reload()
            }
        }
    }

    /// «＋» among the circles. With nobody in the book there is nobody to
    /// pick: the add sheet at once.
    func addToClose() {
        if contacts.isEmpty {
            adding = Adding(invite: "")
        } else {
            choosingClose = true
        }
    }

    /// The «Рядом» picker closed: «Новый человек по ссылке» opens the add sheet.
    func closePickerClosed() {
        guard addByLinkNext else { return }
        addByLinkNext = false
        adding = Adding(invite: "")
    }

    /// A drag among the circles in the book.
    func moveClose(from source: IndexSet, to destination: Int) {
        var close = closeContacts
        close.move(fromOffsets: source, toOffset: destination)
        // The close ones keep their slots in the whole list, in the new order.
        let slots = contacts.indices.filter { contacts[$0].isClose }
        for (slot, person) in zip(slots, close) {
            contacts[slot] = person
        }
        reorderSave?.cancel()
        reorderSave = Task { @MainActor in
            // A moment after the last change, so several moves are one save.
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !Task.isCancelled { savePositions() }
        }
    }

    private func savePositions() {
        let changed = contacts.indices.filter { contacts[$0].position != $0 }
        for index in changed {
            contacts[index].position = index
        }
        let updates = changed.map { (contacts[$0].id, $0) }
        guard !updates.isEmpty, demo == nil else { return }
        let previous = saving
        saving = Task {
            await previous?.value
            do {
                for (id, position) in updates {
                    try await api.updateContact(id, position: position)
                }
            } catch {
                show(tr("Не получилось сохранить порядок"), failed: true)
                await reload()
            }
        }
    }

    /// The code of an invite link (or the bare code), as typed.
    static func inviteID(from text: String) -> String? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for marker in ["/i/", "lovearound://add/", "needed://add/"] {
            if let range = text.range(of: marker, options: .backwards) {
                text = String(text[range.upperBound...])
            }
        }
        // The link ends at a space, a new line or a dot after it in a message:
        // "…/i/GSSV7-A33HN.", "…/i/GSSV7-A33HN\nДобавь меня…".
        text = text.components(separatedBy: CharacterSet(charactersIn: "/?#").union(.whitespacesAndNewlines)).first ?? ""
        text = text.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.symbols))
        // 10 characters of the server's alphabet, dashes anywhere (`GSSV7-A33HN`).
        // The server never says whether a code is taken, so this is the only
        // check a typo gets: no 0, 1, I, L, O or U.
        let alphabet = Set("23456789ABCDEFGHJKMNPQRSTVWXYZ")
        let code = text.uppercased().filter { $0 != "-" }
        guard code.count == 10, code.allSatisfy(alphabet.contains) else { return nil }
        return text
    }

    /// The person's own Love ID, which can't be added to their own book.
    func isOwn(_ code: String) -> Bool {
        let bare = { (code: String) in code.uppercased().filter { $0 != "-" } }
        guard let own = inviteURL.flatMap(Self.inviteID(from:)) else { return false }
        return bare(own) == bare(code)
    }

    var shareText: String {
        tr("Добавь меня по этой ссылке и нажимай сердечко, когда думаешь обо мне ♥") + "\n" + (inviteURL ?? "")
    }

    // MARK: Devices

    func loadDevices() async {
        guard demo == nil else { return }
        let start = unsaved.mark
        do {
            guard let list = try await upToDateDevices() else { return }
            devices = list.map(settled)
            hiddenLost.loaded(devices.map(\.id))
            nightLights.loaded(devices.map(\.id))
            devicesLoaded = true
            keepForNextStart()
            devicesProblem = nil
            mirrorOwnDevice()
            // Changes made on another phone reach a connected toy without reconnecting.
            for device in devices where ToyMessages.needsSettings(
                throughPhone: device.throughPhone, near: toys.near.contains(device.id), applied: device.isApplied
            ) {
                writeSettings(device)
            }
        } catch where unsaved.isOver(start) {
            // Another session's.
        } catch let error as AuthError where error.endsSession {
            signOut()
        } catch {
            devicesProblem = tr("Не получилось загрузить устройства")
        }
    }

    /// A list no save came in the middle of: one that may be older is asked
    /// for again. Nil: the person signed out, or saves kept coming.
    private func upToDateDevices() async throws -> [Device]? {
        for _ in 0..<3 {
            let asked = unsaved.mark
            let list = try await api.devices()
            if unsaved.isOver(asked) { return nil }
            if unsaved.mark == asked { return list }
        }
        return nil
    }

    /// A board of one's own: its token comes back once, to paste into the firmware.
    func addBoard(name: String, capabilities: [String]) async throws -> String {
        if demo != nil {
            devices.append(Device(id: UUID().uuidString, kind: "custom", name: name, capabilities: capabilities, last_seen_at: nil))
            return "dev_demo_7Hq2kLx9WbN4sP0aZr"
        }
        let (device, token) = try await api.addDevice(name: name, capabilities: capabilities)
        devices.append(device)
        return token
    }

    func removeDevice(_ device: Device) async {
        if demo == nil {
            do {
                try await api.deleteDevice(device.id)
            } catch {
                show(tr("Не получилось отключить, попробуй ещё раз"), failed: true)
                return
            }
        }
        forgetDevice(device)
        valueWaits.removeValue(forKey: device.id)?.cancel()
        unsaved.forget(device.id)
        devices.removeAll { $0.id == device.id }
        toysPath.removeAll { $0 == device.id }
    }

    /// Saves a change to a device and shows it as the server now has it;
    /// false if it didn't take (a toast says so).
    @discardableResult
    func changeDevice(_ id: String, _ change: DeviceChange) async -> Bool {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return false }
        // Shown at once; put back if the server says no.
        let before = devices[i]
        devices[i] = change.applied(to: before)
        if demo != nil {
            return true
        }
        let mark = unsaved.mark
        do {
            let answer = try await api.updateDevice(id, change)
            if unsaved.isOver(mark) { return false }
            if unsaved.isStale(id, since: mark) {
                // Its settings may be from before a save that came meanwhile,
                // or the device is gone: the list knows.
                Task { await loadDevices() }
                return true
            }
            unsaved.edited(id)
            let updated = settled(answer)
            if let j = devices.firstIndex(where: { $0.id == id }) {
                devices[j] = updated
                if updated.throughPhone { writeSettings(updated) }
            }
            // This iPhone's own card: its switches here follow.
            if id == ownDeviceID { mirrorOwnDevice() }
            return true
        } catch where unsaved.isOver(mark) {
            // Another session's.
        } catch let error as AuthError where error.endsSession {
            signOut()
        } catch {
            if let j = devices.firstIndex(where: { $0.id == id }) {
                // Its settings are not this change's: they stay as they are now.
                var back = before
                back.takeValues(of: devices[j])
                devices[j] = back
            }
            show((error as? APIError)?.status == 429 ? error.localizedDescription : tr("Не получилось сохранить"), failed: true)
        }
        return false
    }

    /// A board's new token, shown once; the old one stops working at once.
    func newDeviceToken(_ device: Device) async throws -> String {
        if demo != nil {
            return "dev_demo_7Hq2kLx9WbN4sP0aZr4mT8vW3cJ6yQ1n"
        }
        return try await api.newDeviceToken(device.id)
    }

    func findPairing(_ code: String) async throws -> PairingCard {
        if demo != nil {
            return PairingCard(name: "Apple Watch", kind: "watch", capabilities: ["receive", "send"])
        }
        return try await api.findPairing(code)
    }

    func confirmPairing(_ code: String) async throws {
        if demo == nil {
            try await api.confirmPairing(code)
        }
        await loadDevices()
    }

    // MARK: Links

    func handle(url: URL) {
        // The QR of a device and a Love ID, as https links (universal links,
        // once lovearound.me says the app may take them).
        if url.scheme == "https", url.host == "lovearound.me" {
            if let code = Self.pairCode(from: url) {
                openPairing(code)
            } else if url.path.contains("/i/"), let invite = Self.inviteID(from: url.absoluteString) {
                openAdding(invite)
            }
            return
        }
        guard url.scheme == Config.urlScheme else { return }
        switch url.host {
        case "pair":
            if let code = Self.pairCode(from: url) { openPairing(code) }
        case "add":
            // The whole link, not url.path: its leading "/" would leave inviteID an empty id.
            guard let invite = Self.inviteID(from: url.absoluteString) else { return }
            openAdding(invite)
        default:
            break
        }
    }

    private func openAdding(_ invite: String) {
        guard signedIn, !verifying else { pendingAdd = invite; return }
        // One's own Love ID, opened from a chat it was sent to: there is no
        // one to add, say what it is instead.
        if isOwn(invite) {
            show(tr("Это твоя ссылка: по ней тебя добавляют другие."))
            return
        }
        tab = .book
        pairing = nil
        adding = Adding(invite: invite)
    }

    private func openPairing(_ code: String) {
        guard signedIn, !verifying else { pendingPair = code; return }
        tab = .toys
        adding = nil
        pairing = Pairing(code: code)
    }

    /// The six digits of lovearound.me/login/devices#482913 (the watch's QR)
    /// or lovearound://pair/482913.
    static func pairCode(from url: URL) -> String? {
        let candidate: String?
        if url.scheme == "https" {
            guard url.path.hasPrefix("/login/devices") else { return nil }
            candidate = url.fragment
        } else {
            candidate = url.pathComponents.last
        }
        guard let code = candidate?.filter({ $0 != " " }), code.count == 6, code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return code
    }

    // MARK: Account

    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        appleNonce = AppleSignIn.newNonce()
        request.requestedScopes = [.email]
        request.nonce = AppleSignIn.sha256(appleNonce)
    }

    func appleFinished(_ result: Result<ASAuthorization, Error>) {
        // Cancelled by the person: nothing to say.
        guard case .success(let authorization) = result,
              let identityToken = AppleSignIn.identityToken(authorization) else { return }
        let nonce = appleNonce
        busy = true
        signInProblem = nil
        Task {
            defer { busy = false }
            do {
                let user = try await AppleSignIn.firebase(identityToken: identityToken, rawNonce: nonce)
                try auth.adopt(apple: user)
                didSignIn()
            } catch AppleSignIn.Failure.emailExists {
                signInProblem = tr("С этой почтой уже есть аккаунт. Войди так же, как в прошлый раз.")
            } catch AppleSignIn.Failure.network {
                signInProblem = tr("Нет связи, проверь интернет")
            } catch {
                signInProblem = tr("Не получилось войти. Попробуй ещё раз.")
            }
        }
    }

    /// «Войти через Google»: Google's account chooser over the app.
    func signInWithGoogle() async {
        signInProblem = nil
        busy = true
        defer { busy = false }
        do {
            let token = try await GoogleAccount.idToken()
            try await auth.signIn(google: token)
            didSignIn()
        } catch GoogleAccount.Failure.cancelled {
            // Closed by the person: nothing to say.
        } catch let error as AuthError {
            signInProblem = error.localizedDescription
        } catch {
            signInProblem = tr("Не получилось войти. Попробуй ещё раз.")
        }
    }

    /// «Войти по почте»: signs in, or makes the account. What went wrong, for
    /// the form, or nil once in.
    func signInWithEmail(_ email: String, password: String) async -> String? {
        busy = true
        defer { busy = false }
        do {
            let made = try await auth.signIn(email: email, password: password)
            // The link to confirm the address; not sent (offline, too many
            // tries): «Отправить ещё раз» is on the screen that follows.
            if made { await sendVerification() }
            didSignIn(made: made)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// «Забыли пароль?»: what to tell the person.
    func sendPasswordReset(_ email: String) async -> String {
        do {
            try await auth.sendPasswordReset(email: email)
            return tr("Письмо для нового пароля отправлено")
        } catch {
            return error.localizedDescription
        }
    }

    private func didSignIn(made: Bool = false) {
        signInProblem = nil
        signedIn = true
        email = auth.session?.email
        provider = auth.provider
        tab = .hearts
        if !defaults.bool(forKey: "howItWorksSeen") { howItWorks = true }
        let unconfirmed = provider == "password" && !auth.verified
        if unconfirmed && Self.appRequiresVerify {
            // The address first; the book, the socket and an add or a
            // pairing waiting here come after the link (checkVerified).
            verifyMade = made
            requireVerify()
            return
        }
        if receiveHere { stream.start() }
        Task { await reload() }
        Task { await refreshPush() }
        if unconfirmed && made {
            // Just made: the email went; the screen says so, with «Позже»,
            // and an add or a pairing waiting here comes after it.
            verifyMade = true
            verifyCanWait = true
            verifying = true
            return
        }
        openPending()
    }

    /// An add or a pairing that waited for sign-in (and for «Проверь почту»).
    private func openPending() {
        if let invite = pendingAdd {
            pendingAdd = nil
            openAdding(invite)
        } else if let code = pendingPair {
            pendingPair = nil
            openPairing(code)
        }
    }

    // MARK: Confirming the address

    /// An email account whose address isn't confirmed, or the server refused
    /// it so: «Проверь почту», the socket at rest, until the link.
    private func requireVerify() {
        guard signedIn, !verifying || verifyCanWait else { return }
        stream.stop()
        verifyCanWait = false
        verifying = true
        if demo == nil { defaults.set(true, forKey: "verifyNeeded") }
        // An account made before there were emails, or one sent long ago: one goes now.
        if Date().timeIntervalSince(verifySentAt) > 3600 { Task { await sendVerification() } }
    }

    /// «Позже»: on to the app, only while the server doesn't ask for it.
    func laterVerify() {
        guard verifying, verifyCanWait else { return }
        verifying = false
        verifyCanWait = false
        verifyMade = false
        openPending()
    }

    /// The email with the link; what went wrong, or nil.
    @discardableResult
    func sendVerification() async -> String? {
        verifySentAt = Date()
        defaults.set(verifySentAt, forKey: "verifySentAt")
        guard demo == nil else { return nil }
        do {
            try await auth.sendVerification()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// «Я подтвердил(а)», or back in the app: looks the account up and takes a
    /// fresh token. What to tell the person, or nil (confirmed, or `quiet`).
    @discardableResult
    func checkVerified(quiet: Bool = false) async -> String? {
        guard verifying else { return nil }
        let done: Bool
        do {
            done = demo == nil ? try await auth.checkVerified() : false
        } catch {
            return quiet ? nil : error.localizedDescription
        }
        guard done else {
            return quiet ? nil : tr("Пока не видим подтверждения. Нажми ссылку в письме и попробуй ещё раз.")
        }
        let waited = !verifyCanWait
        verifying = false
        verifyCanWait = false
        verifyMade = false
        defaults.removeObject(forKey: "verifyNeeded")
        if waited {
            if receiveHere { stream.start() }
            Task { await reload() }
            Task { await refreshPush() }
        }
        openPending()
        return nil
    }

    /// «Выйти»: this iPhone stops taking the account's notifications first,
    /// while it still can say so.
    func signOutHere() async {
        if demo == nil {
            pushSync?.cancel()
            if let id = ownDeviceID {
                // This iPhone leaves the account's devices, and its address with it.
                try? await api.deleteDevice(id)
            } else if let token = push.token {
                try? await api.deletePush(token: token)
            }
        }
        signOut()
    }

    /// Also when the session is lost (the account deleted elsewhere): then
    /// the server can't be told to forget this iPhone, so the iPhone itself
    /// stops taking notifications until someone signs in again.
    func signOut() {
        stream.stop()
        pushSync?.cancel()
        pushSent = nil
        if demo == nil { rememberOwnDevice(nil) }
        cannotMakeDevice = false
        cacheSave?.cancel()
        // A demo's «Выйти» only shows the sign-in screen: the phone's real
        // session, cache and notifications stay as they are.
        if demo == nil {
            push.forget()
            try? FileManager.default.removeItem(at: Self.cacheURL)
            auth.signOut()
            WidgetData.clear()
        }
        goingOffline?.cancel()
        offline = false
        signedIn = false
        email = nil
        provider = nil
        verifying = false
        verifyCanWait = false
        verifyMade = false
        if demo == nil { defaults.removeObject(forKey: "verifyNeeded") }
        inviteURL = nil
        contacts = []
        loaded = false
        devices = []
        devicesLoaded = false
        toysPath = []
        adding = nil
        pairing = nil
        connecting = nil
        toyGone = nil
        unsaved.clear()
        valueWaits.values.forEach { $0.cancel() }
        valueWaits = [:]
        if demo == nil { toys.reset() }
        choosingClose = false
        outgoing = nil
        incoming = false
        notifyIntro = false
        howItWorks = false
        starting = false
        sharedLoveID = false
        settingsPath = []
        tab = .hearts
        // Not carried over to whoever signs in here next.
        lastSent = [:]
        pausedUntil = nil
        hiddenLost.clear()
        nightLights.clear()
        anyoneSend?.cancel()
        sendingAnyone = false
        anyoneWait.clear()
    }

    /// `appleCode`: from «Войти через Apple» asked once more just now, for an
    /// account that signs in with Apple. With it Apple forgets the app too
    /// (its list «Вход с Apple» in the iPhone's settings), as the App Store asks.
    func deleteAccount(appleCode: String? = nil) async throws {
        if demo == nil {
            if let appleCode, let idToken = try? await auth.token() {
                await AppleSignIn.revoke(authorizationCode: appleCode, idToken: idToken)
            }
            try await api.deleteMe()
        }
        signOut()
    }

    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    // MARK: What was there last time

    /// The book, the devices and the Love ID as the server last gave them:
    /// drawn at once on the next start, then replaced by the server's, so the
    /// screens don't start empty and fill in. On this iPhone only, and gone
    /// on signing out.
    private struct LastSeen: Codable {
        var invite: String?
        var contacts: [Contact]
        var devices: [Device]?
    }

    private static var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("last-seen.json")
    }

    private func drawLastSeen() {
        guard let data = try? Data(contentsOf: Self.cacheURL),
              let last = try? JSONDecoder().decode(LastSeen.self, from: data) else { return }
        inviteURL = last.invite
        contacts = last.contacts
        loaded = true
        if let devices = last.devices {
            self.devices = devices
            devicesLoaded = true
        }
    }

    /// After a moment: a new order changes many contacts one by one.
    private func keepForNextStart() {
        guard demo == nil, signedIn, loaded else { return }
        cacheSave?.cancel()
        let last = LastSeen(invite: inviteURL, contacts: contacts, devices: devicesLoaded ? devices : nil)
        cacheSave = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            Self.shareWithWidgets(last.contacts)
            guard let data = try? JSONEncoder().encode(last) else { return }
            let url = Self.cacheURL
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// The widgets, Control Center buttons and Siri draw and name people
    /// from this copy: close first, each group in the owner's order.
    private static func shareWithWidgets(_ contacts: [Contact]) {
        let people = contacts
            .sorted { $0.isClose != $1.isClose ? $0.isClose : $0.position < $1.position }
            .map { WidgetData.Person(id: $0.id, label: $0.label, color: $0.color, close: $0.isClose) }
        guard people != WidgetData.people else { return }
        WidgetData.save(people: people)
        LoveAroundShortcuts.updateAppShortcutParameters()
    }

    // MARK: Demo

    func demoShowNotifyIntro() {
        notifyIntro = true
    }

    func demoShowHowItWorks() {
        howItWorks = true
    }

    /// `made`: the account was made just now (with «Позже»); otherwise the server asked for it.
    func demoShowVerify(made: Bool) {
        provider = "password"
        verifySentAt = Date().addingTimeInterval(-20)
        verifyMade = made
        verifyCanWait = made
        verifying = true
    }

    func demoSet(signedIn: Bool, contacts: [Contact], devices: [Device] = [], tab: Tab = .hearts,
                 justSent: String? = nil, outgoing: Outgoing? = nil, pausedUntil: Date? = nil,
                 receiveHere: Bool = true, quietHours: QuietHours? = nil,
                 starting: Bool = false, sharedLoveID: Bool = false, notificationsOff: Bool = false,
                 bluetoothOff: Bool = false) {
        self.signedIn = signedIn
        email = signedIn ? "anna@example.com" : nil
        provider = signedIn ? "apple.com" : nil
        inviteURL = signedIn ? "https://lovearound.me/i/GSSV7-A33HN" : nil
        self.contacts = contacts
        loaded = signedIn
        rememberOwnDevice(devices.contains { $0.id == Demo.ownID } ? Demo.ownID : nil)
        self.devices = devices
        devicesLoaded = signedIn
        toys.demoNear(devices.filter(\.throughPhone).map(\.id))
        self.tab = tab
        self.justSent = justSent
        self.outgoing = outgoing
        toast = nil
        anyoneWait.clear()
        self.receiveHere = receiveHere
        self.pausedUntil = pausedUntil
        self.quietHours = quietHours
        // As after a real reload: an empty book starts «С чего начать».
        self.starting = starting || (signedIn && contacts.isEmpty)
        self.sharedLoveID = sharedLoveID
        demoNotificationsOff = notificationsOff
        demoBluetoothOff = bluetoothOff
        lastSent = [:]
    }
}
