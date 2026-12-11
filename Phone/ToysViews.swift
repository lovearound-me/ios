import SwiftUI
import UIKit

/// The person's own devices: a watch, a lamp, a board. A device joins by
/// the six digits on its screen, or a board by its token.
struct ToysView: View {
    @EnvironmentObject var model: AppModel
    @State private var removing: Device?

    var body: some View {
        NavigationStack(path: $model.toysPath) {
            List {
                Section {
                    Text(tr("Всё, куда приходят твои сердечки: приложения, часы, лампы и Telegram."))
                        .font(.app(15))
                        .foregroundStyle(Theme.muted)
                        // The list's own insets: on iOS 26 a row narrower than
                        // them gets its first letter cut at the left edge.
                        .listRowBackground(Color.clear)
                }
                if let problem = model.devicesProblem {
                    Section { Text(problem).foregroundStyle(Theme.danger) }
                        .listRowBackground(Theme.field)
                } else if !model.devicesLoaded {
                    Section { ProgressView() }
                        .listRowBackground(Theme.field)
                } else if model.devices.isEmpty {
                    Section(tr("Устройства")) {
                        Text(tr("Пока ни одного."))
                            .foregroundStyle(Theme.muted)
                    }
                    .listRowBackground(Theme.field)
                }
                ForEach(Kinds.groups(model.devices), id: \.0) { group, devices in
                    Section {
                        ForEach(devices) { device in
                            let own = device.id == model.ownDeviceID
                            NavigationLink(value: device.id) {
                                DeviceRow(device: device, own: own)
                            }
                            .accessibilityIdentifier("device-" + device.id)
                            .swipeActions {
                                // This iPhone itself: it would come back at once.
                                if !own {
                                    Button(RemovalWords(device).button, role: .destructive) { removing = device }
                                }
                            }
                        }
                    } header: {
                        Text(group == .apps ? tr("Приложения") : tr("Часы, лампы, платы"))
                    } footer: {
                        if group == .apps {
                            Text(tr("Входят под твоим аккаунтом, токена у них нет."))
                        }
                    }
                    .listRowBackground(Theme.field)
                }
                Section {
                    Button { model.connecting = AppModel.Connecting() } label: {
                        Label(tr("Подключить устройство"), systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("connectDevice")
                } footer: {
                    Text(tr("Рядом по Bluetooth, по коду на шесть цифр или своя плата с токеном."))
                }
                .listRowBackground(Theme.field)
                Section {
                    Link(destination: URL(string: Config.site + "/docs")!) {
                        Label(tr("Как подключить свою плату"), systemImage: "book")
                    }
                }
                .listRowBackground(Theme.field)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(tr("Устройства"))
            .navigationDestination(for: String.self) { element in
                ToysView.destination(element)
            }
            .refreshable { await model.loadDevices() }
            .task { await model.loadDevices() }
            .sheet(item: $model.connecting) { connecting in
                ConnectView(connecting)
            }
            .alert(tr("«{name}» отключено", ["name": model.toyGone?.name ?? ""]),
                   isPresented: Binding(get: { model.toyGone != nil }, set: { if !$0 { model.toyGone = nil } })) {
                Button(tr("Понятно"), role: .cancel) { model.toyGone = nil }
            } message: {
                Text(model.toyGone?.heard == true
                     ? tr("Игрушка забыла твой аккаунт и настройки. Чтобы подключить её к другому телефону, убери её ещё в Настройках iPhone → Bluetooth («Забыть это устройство»).")
                     : tr("Игрушки не было рядом, и она ещё помнит этот телефон. Сбрось её (как — в её инструкции) и убери в Настройках iPhone → Bluetooth («Забыть это устройство»)."))
            }
            .alert(removing.map { RemovalWords($0).title } ?? "",
                   isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button(removing.map { RemovalWords($0).button } ?? "", role: .destructive) {
                    if let device = removing {
                        Task { await model.removeDevice(device) }
                    }
                    removing = nil
                }
                Button(tr("Отмена"), role: .cancel) { removing = nil }
            } message: {
                Text(removing.map { RemovalWords($0).message } ?? "")
            }
        }
    }
}

extension ToysView {
    /// A page in «Устройства»: a device's card, or one of its pages.
    @ViewBuilder
    static func destination(_ element: String) -> some View {
        let (page, id) = DeviceCard.page(element)
        switch page {
        case "who": DeviceWhoView(id: id)
        case "does": DeviceDoesView(id: id)
        case "name": DeviceNameView(id: id)
        case "book": DeviceBookView(id: id)
        case "part":
            let (device, part) = DeviceCard.page(id)
            PartView(id: device, partID: part)
        default: DeviceCard(id: id)
        }
    }
}

/// A row of «Устройства»: the icon, the name, «<kind name> · <status>».
struct DeviceRow: View {
    let device: Device
    /// The device this iPhone is: «это устройство».
    var own = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: device.about == nil ? DeviceRow.symbol(device.kind) : "heart")
                .font(.app(18))
                .foregroundStyle(Theme.ink)
                .frame(width: 40, height: 40)
                .background(Theme.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(device.name)
                    .font(.app(17))
                    .foregroundStyle(Theme.ink)
                (Text(Kinds.info(device.kind).name + " · ").foregroundColor(Theme.muted) + DeviceRow.text(Kinds.status(device, own: own)))
                    .font(.app(13))
            }
        }
        .accessibilityElement(children: .combine)
    }

    static func symbol(_ kind: String?) -> String {
        Kinds.info(kind).symbol
    }

    static func text(_ status: DeviceStatus) -> Text {
        switch status.tone {
        case .plain: return Text(status.text).foregroundColor(Theme.muted)
        case .ok: return Text(status.text).foregroundColor(Theme.ok)
        case .danger: return Text(status.text).foregroundColor(Theme.danger)
        }
    }

    /// « · был онлайн 5 минут назад», or that it never connected.
    static func seen(_ device: Device) -> String {
        guard let seen = Kinds.date(device.last_seen_at) else {
            return tr(" · ещё не подключался")
        }
        let ago = RelativeDateTimeFormatter().localizedString(for: seen, relativeTo: Date())
        return tr(" · был онлайн {ago}", ["ago": ago])
    }
}

/// How taking a device off is said: a phone or a computer comes back by
/// itself, Telegram is unlinked, the rest are disconnected.
struct RemovalWords {
    let title: String
    let message: String
    let button: String
    /// Under the card's button.
    let footer: String

    init(_ device: Device) {
        switch Kinds.removal(device) {
        case .hide:
            title = tr("Убрать «{name}» из списка?", ["name": device.name])
            message = device.isComputer
                ? tr("Пока на нём открыто приложение, он вернётся. Чтобы сердечки сюда не приходили, выключи «Получать сердечки».")
                : tr("Он вернётся, когда на нём снова откроют приложение. Чтобы сердечки туда не приходили, выключи «Получать сердечки».")
            button = tr("Убрать из списка")
            footer = message
        case .unlink:
            title = tr("Отвязать Telegram?")
            message = tr("Бот забудет этот чат. Привязать снова можно в самом боте.")
            button = tr("Отвязать Telegram")
            footer = message
        case .disconnect:
            title = tr("Отключить {name}?", ["name": device.name])
            message = tr("Оно перестанет получать и отправлять сердечки. Подключить снова можно в любой момент.")
            button = tr("Отключить")
            footer = device.isWatch ? tr("Вернуть их можно по коду с экрана часов.")
                : device.bluetoothSetup ? tr("Вернуть его можно через «Подключить устройство» → «Рядом, по Bluetooth».")
                : device.paired ? tr("Вернуть его можно по коду с экрана устройства.") : ""
        }
    }
}

/// «Подключить по коду»: the six digits a watch or a lamp shows. The device
/// gets its token from the server; this phone never sees it.
struct PairView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// Set inside «Подключить устройство»: «Готово» closes that whole sheet.
    @Environment(\.connectClose) private var closeAll

    @State private var code: String
    @State private var card: PairingCard?
    @State private var looking = false
    @State private var busy = false
    @State private var problem: String?
    @State private var done: String?
    @FocusState private var focused: Bool

    init(code: String = "") {
        _code = State(initialValue: code)
    }

    var body: some View {
        Form {
            if let done {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.app(44))
                            .foregroundStyle(Theme.ok)
                        Text(tr("Подключено"))
                            .font(.app(22, weight: .bold))
                        Text(tr("{name} теперь в твоём аккаунте.", ["name": done]))
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } else {
                Section {
                    TextField("000 000", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.app(30, weight: .semibold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .focused($focused)
                        .accessibilityLabel(tr("Код с экрана устройства"))
                        .accessibilityIdentifier("pairCode")
                        .onChange(of: code) { _, typed in
                            let digits = String(typed.filter(\.isNumber).prefix(6))
                            if digits != typed { code = digits }
                            card = nil
                            problem = nil
                            look()
                        }
                } header: {
                    Text(tr("Код с экрана устройства"))
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(Theme.danger)
                    } else if looking {
                        Text(tr("Ищем устройство…"))
                    } else if card == nil {
                        Text(tr("Цифры видны на экране часов, лампы или другого устройства. Код живёт 10 минут."))
                    }
                }
                if let card {
                    Section {
                        Label(card.name, systemImage: DeviceRow.symbol(card.kind))
                            .font(.app(17, weight: .semibold))
                        ForEach(promises(card.capabilities), id: \.self) { line in
                            Text("· " + line).foregroundStyle(Theme.muted)
                        }
                    }
                    Section(tr("В аккаунт")) {
                        Text(model.email ?? "")
                    }
                    Section {
                        Button(action: confirm) {
                            Text(busy ? tr("Подключаем…") : tr("Подключить"))
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(busy)
                        .accessibilityIdentifier("confirmPairing")
                    } footer: {
                        Text(tr("Подключай только свои устройства. Если код тебе прислали, не вводи его."))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(tr("Подключить устройство"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if done != nil {
                    Button(tr("Готово")) { (closeAll ?? { dismiss() })() }
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                // Pushed in «Подключить устройство», the back button does it.
                if done == nil, closeAll == nil {
                    Button(tr("Отмена")) { dismiss() }
                }
            }
        }
        .onAppear {
            if code.isEmpty { focused = true } else { look() }
        }
    }

    /// What the card promises, from what the device asked for. The server
    /// holds the device to it: without `send` it can't read the people either.
    private func promises(_ caps: [String]) -> [String] {
        let receives = caps.contains("receive"), sends = caps.contains("send")
        if receives && sends { return [tr("увидит твоих людей"), tr("будет отправлять и получать сигналы")] }
        if sends { return [tr("увидит твоих людей"), tr("будет отправлять сигналы, получать не будет")] }
        return [tr("будет получать сигналы"), tr("людей не увидит, отправлять не сможет")]
    }

    private func message(_ error: Error) -> String {
        let status = (error as? APIError)?.status
        if status == 404 { return tr("Такого кода нет или он устарел. Проверь цифры или попроси у устройства новый.") }
        return (error as? LocalizedError)?.errorDescription ?? tr("Не получилось, попробуй ещё раз")
    }

    private func look() {
        guard code.count == 6, !looking else { return }
        let wanted = code
        looking = true
        Task {
            defer { looking = false }
            do {
                let found = try await model.findPairing(wanted)
                if code == wanted { card = found }
            } catch {
                if code == wanted { problem = message(error) }
            }
        }
    }

    private func confirm() {
        guard let card else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                try await model.confirmPairing(code)
                done = card.name
            } catch {
                problem = message(error)
                if (error as? APIError)?.status == 404 { self.card = nil }
            }
        }
    }
}

/// A board of one's own: a name and what it does, then its token, shown once.
struct BoardView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.connectClose) private var closeAll

    @State private var name = ""
    @State private var receives = true
    @State private var sends = true
    @State private var busy = false
    @State private var problem: String?
    @State private var token: String?
    @State private var copied = false

    init(shownToken: String? = nil) {
        _token = State(initialValue: shownToken)
        if shownToken != nil { _name = State(initialValue: Demo.devices[1].name) }
    }

    var body: some View {
        Form {
            if let token {
                Section {
                    Text(token)
                        .font(.app(15, design: .monospaced))
                        .textSelection(.enabled)
                        .accessibilityIdentifier("boardToken")
                    Button {
                        UIPasteboard.general.string = token
                        copied = true
                    } label: {
                        Label(copied ? tr("Скопировано") : tr("Скопировать токен"),
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                } header: {
                    Text(tr("«{name}» подключено", ["name": name]))
                } footer: {
                    Text(tr("Это токен устройства. Мы покажем его только сейчас: скопируй и вставь в прошивку. С ним можно отправлять сердечки от твоего имени, так что никому не показывай."))
                }
                Section {
                    Link(destination: URL(string: Config.site + "/docs")!) {
                        Label(tr("Как подключить свою плату"), systemImage: "book")
                    }
                }
            } else {
                Section(tr("Название")) {
                    TextField(tr("Например, Котик на полке"), text: $name)
                        .accessibilityIdentifier("boardName")
                }
                Section {
                    Toggle(tr("Принимает сердечки"), isOn: $receives)
                    Toggle(tr("Отправляет сердечки"), isOn: $sends)
                }
                if let problem {
                    Section { Text(problem).foregroundStyle(Theme.danger) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(tr("Своя плата"))
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(token != nil && !copied)
        .navigationBarBackButtonHidden(token != nil)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if token == nil, closeAll == nil {
                    Button(tr("Отмена")) { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                if token == nil {
                    Button(tr("Подключить"), action: create)
                        .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty || (!receives && !sends))
                        .accessibilityIdentifier("createBoard")
                } else {
                    Button(tr("Готово")) { (closeAll ?? { dismiss() })() }
                }
            }
        }
    }

    private func create() {
        busy = true
        problem = nil
        let caps = (receives ? ["receive"] : []) + (sends ? ["send"] : [])
        Task {
            defer { busy = false }
            do {
                token = try await model.addBoard(name: name.trimmingCharacters(in: .whitespaces), capabilities: caps)
            } catch APIError.status(409, let code) where ["too many devices", "too_many_devices"].contains(code) {
                problem = tr("Устройств уже много, отключи лишние")
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? tr("Не получилось, попробуй ещё раз")
            }
        }
    }
}
