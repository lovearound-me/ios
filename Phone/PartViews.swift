import SwiftUI

/// A part's page, drawn from the catalog: only the settings the device
/// listed for it. A change shows at once and goes to the server a moment
/// later; the line on top says whether the device has it yet.
struct PartView: View {
    @EnvironmentObject var model: AppModel
    let id: String
    let partID: String

    private var device: Device? { model.devices.first { $0.id == id } }
    private var part: DevicePart? { device?.about?.shownParts.first { $0.id == partID } }

    var body: some View {
        Group {
            if let device, let part, let kind = part.known {
                ScrollViewReader { scroll in
                    List {
                        Section {
                            AppliedLine(device: device)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                        }
                        page(kind, device, part, scroll)
                    }
                }
                .scrollContentBackground(.hidden)
                .safeAreaInset(edge: .bottom) {
                    if kind != .button {
                        Button {
                            Task { await model.preview(device) }
                        } label: {
                            Label(tr("Пробное сердечко"), systemImage: "heart.fill")
                        }
                        .buttonStyle(WideButton(filled: true))
                        .shadow(color: Theme.link.opacity(0.28), radius: 9, y: 6)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .accessibilityIdentifier("partPreview")
                    }
                }
            } else {
                Text(tr("Этого устройства уже нет"))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .tint(Theme.link)
        .background(Theme.paper)
        .navigationTitle(part.flatMap { device?.about?.title($0) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func page(_ kind: PartKind, _ device: Device, _ part: DevicePart, _ scroll: ScrollViewProxy) -> some View {
        let its = PartSetter(model: model, device: device, part: part)
        switch kind {
        case .light: LightPage(its: its, scroll: scroll)
        case .sound: SoundPage(its: its)
        case .vibration: VibrationPage(its: its)
        case .motion: MotionPage(its: its)
        case .switch: SwitchPage(its: its)
        case .screen: ScreenPage(its: its)
        case .button: ButtonPage(its: its)
        }
    }
}

/// Reads and writes one part's settings.
@MainActor
struct PartSetter {
    let model: AppModel
    let device: Device
    let part: DevicePart

    func has(_ setting: String) -> Bool { part.has(setting) }
    /// As the model has it now: `device` is a copy from the last drawing, and
    /// two changes in a row would undo each other.
    func value(_ setting: String) -> JSONValue {
        (model.devices.first { $0.id == device.id } ?? device).value(part, setting)
    }
    func put(_ setting: String, _ value: JSONValue) { model.setValue(device.id, part, setting, value) }

    /// Changes one field of the night light and leaves the rest; nothing if it
    /// went off by now. One without a color gets the color its row shows.
    func putNight(_ field: String, _ value: JSONValue) {
        let now = self.value("idle")
        guard now["brightness"]?.int != nil, now[field] != value else { return }
        let color = JSONValue.string(now["color"]?.string ?? Catalog.pink)
        if let new = now.with("color", color)?.with(field, value) { put("idle", new) }
    }

    /// The night light on or off; on, it is as it was before, or the heart's
    /// color, dim.
    func switchNight(_ on: Bool) {
        let now = value("idle")
        guard on else {
            if now["brightness"]?.int != nil { model.nightLights.remember(device.id, part.id, now) }
            put("idle", .string("off"))
            return
        }
        let last = model.nightLights.last(device.id, part.id)
        let color = [last?["color"]?.string, text("color")].compactMap { $0 }.first { Catalog.color($0) != nil } ?? Catalog.pink
        let level = min(max(last?["brightness"]?.int ?? 10, 1), 100)
        put("idle", .object(["color": .string(color), "brightness": .int(level)]))
    }

    func bool(_ setting: String) -> Binding<Bool> {
        Binding(get: { value(setting).bool ?? false }, set: { put(setting, .bool($0)) })
    }

    func level(_ setting: String) -> Binding<Double> {
        Binding(get: { Double(value(setting).int ?? 0) }, set: { new in
            let whole = Int(new.rounded())
            if whole != value(setting).int { put(setting, .int(whole)) }
        })
    }

    func int(_ setting: String) -> Binding<Int> {
        Binding(get: { value(setting).int ?? 0 }, set: { put(setting, .int($0)) })
    }

    func text(_ setting: String) -> String { value(setting).string ?? "" }
}

/// «Настройки применены», or that the change waits for the device.
struct AppliedLine: View {
    @EnvironmentObject var model: AppModel
    let device: Device

    private var reachable: Bool {
        device.throughPhone ? model.toys.near.contains(device.id) : device.online == true
    }

    var body: some View {
        if device.isApplied {
            Label(tr("Настройки применены"), systemImage: "checkmark")
                .font(.app(14))
                .foregroundStyle(Theme.ok)
                .accessibilityIdentifier("appliedLine")
        } else {
            Label {
                Text(reachable ? tr("Передаём устройству…")
                     : tr("Сейчас не на связи. Применится, когда устройство выйдет на связь."))
                    .foregroundStyle(Theme.ink)
            } icon: {
                Image(systemName: "clock").foregroundStyle(Theme.star)
            }
                .font(.app(14))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.star.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("pendingLine")
        }
    }
}

/// «Свет»: two sections, each a switch with its settings under it while it is
/// on. A heart: the device's own effects, a color, brightness; a night light:
/// a color, brightness. How fast an effect goes and how long it lasts is the
/// device's own business.
private struct LightPage: View {
    let its: PartSetter
    let scroll: ScrollViewProxy

    var body: some View {
        let on = its.bool("on")
        Section {
            Toggle(tr("Светиться на сердечко"), isOn: on)
                .accessibilityIdentifier("partOn")
            if on.wrappedValue { heart }
        }
        .listRowBackground(Theme.field)
        if its.has("idle") {
            Section { nightLight }
                .listRowBackground(Theme.field)
        }
    }

    @ViewBuilder
    private var heart: some View {
        let effects = its.has("effect") ? its.part.effects ?? [] : []
        let effect = its.text("effect")
        if !effects.isEmpty {
            Chips(options: effects, picked: effect, name: { Catalog.effect($0, its.part) }) { its.put("effect", .string($0)) }
        }
        // A rainbow, or an effect the device says so of, has its own colors:
        // none to pick.
        if its.has("color"), effects.isEmpty || Catalog.usesColor(effect, its.part) {
            ColorRow(title: tr("Цвет"), id: "color", color: its.text("color"), random: true, scroll: scroll) {
                its.put("color", .string($0))
            }
        }
        if its.has("brightness") { LevelRow(title: tr("Яркость"), value: its.level("brightness"), range: 1...100, percent: true) }
        if its.has("auto_brightness") { Toggle(tr("Яркость по освещению"), isOn: its.bool("auto_brightness")) }
    }

    @ViewBuilder
    private var nightLight: some View {
        let idle = its.value("idle")
        let level = idle["brightness"]?.int
        Toggle(tr("Ночник между сердечками"), isOn: Binding(get: { level != nil }, set: { its.switchNight($0) }))
            .accessibilityIdentifier("nightLight")
        if let level {
            ColorRow(title: tr("Цвет ночника"), id: "nightColor", color: idle["color"]?.string ?? Catalog.pink, scroll: scroll) {
                its.putNight("color", .string($0))
            }
            LevelRow(title: tr("Яркость ночника"), value: Binding(get: { Double(level) }, set: { its.putNight("brightness", .int(Int($0.rounded()))) }),
                     range: 1...100, percent: true)
        }
    }
}

/// A color: the one it has now; a tap opens the twelve under it, another
/// closes them. With `random`, also a different one for every heart.
private struct ColorRow: View {
    let title: String
    let id: String
    let color: String
    var random = false
    let scroll: ScrollViewProxy
    let pick: (String) -> Void
    @State private var open = false

    private var isRandom: Bool { random && color == "random" }

    var body: some View {
        let index = Palette.all.indices.first { Catalog.hex($0) == color.uppercased() }
        DisclosureGroup(isExpanded: $open) {
            ColorSwatches(selection: Binding(get: { index ?? -1 }, set: { pick(Catalog.hex($0)) }), id: id)
                .id(random ? id : id + "Last")
            if random {
                Button { pick("random") } label: {
                    HStack(spacing: 10) {
                        ColorDot(color: nil, size: 22)
                        Text(tr("Случайный цвет")).foregroundStyle(Theme.ink)
                        Spacer()
                        if isRandom {
                            Image(systemName: "checkmark").font(.app(15, weight: .bold)).foregroundStyle(Theme.link)
                        }
                    }
                }
                .accessibilityIdentifier(id + "Random")
                .accessibilityAddTraits(isRandom ? .isSelected : [])
                .id(id + "Last")
            }
        } label: {
            Text(title)
        }
        .disclosureGroupStyle(ColorDisclosure(color: isRandom ? nil : Catalog.color(color) ?? .clear,
                                              name: isRandom ? tr("Случайный цвет") : index.map { Palette.all[$0].name } ?? color, id: id))
        .onChange(of: open) { _, open in
            // They may open behind the button at the bottom, as if the tap did nothing.
            guard open else { return }
            DispatchQueue.main.async { withAnimation { scroll.scrollTo(id + "Last") } }
        }
    }
}

/// A color's circle; nil is a different one each time.
private struct ColorDot: View {
    let color: Color?
    let size: CGFloat

    var body: some View {
        Group {
            if let color {
                Circle().fill(color)
            } else {
                Circle().fill(AngularGradient(colors: [0xF07A62, 0xE5A93B, 0x6FAE7C, 0x3FB3A8, 0x4E9BD8, 0x9B83DD, 0xE86A9A, 0xF07A62].map { Color(hex: $0) },
                                              center: .center))
            }
        }
        .frame(width: size, height: size)
    }
}

/// «Цвет ● ⌄»: the row shows and hides what is under it, with no line
/// between. A real DisclosureGroup, so VoiceOver says whether it is expanded.
private struct ColorDisclosure: DisclosureGroupStyle {
    let color: Color?
    let name: String
    let id: String

    func makeBody(configuration: Configuration) -> some View {
        Button { withAnimation { configuration.isExpanded.toggle() } } label: {
            HStack(spacing: 10) {
                configuration.label.foregroundStyle(Theme.ink)
                Spacer()
                ColorDot(color: color, size: 24)
                Image(systemName: configuration.isExpanded ? "chevron.up" : "chevron.down")
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(name)
        .accessibilityIdentifier(id)
        .listRowSeparator(configuration.isExpanded ? .hidden : .automatic, edges: .bottom)
        if configuration.isExpanded {
            configuration.content.listRowSeparator(.hidden, edges: .top)
        }
    }
}

private struct SoundPage: View {
    let its: PartSetter

    var body: some View {
        Section {
            Toggle(tr("Звук на сердечко"), isOn: its.bool("on"))
                .accessibilityIdentifier("partOn")
        }
        .listRowBackground(Theme.field)
        Section {
            if its.has("melody"), let melodies = its.part.melodies, !melodies.isEmpty {
                Chips(options: melodies, picked: its.text("melody"), name: Catalog.melody) { its.put("melody", .string($0)) }
            }
            if its.has("volume") { LevelRow(title: tr("Громкость"), value: its.level("volume"), range: 0...100, percent: true) }
        }
        .listRowBackground(Theme.field)
    }
}

private struct VibrationPage: View {
    let its: PartSetter

    var body: some View {
        Section {
            Toggle(tr("Вибрировать на сердечко"), isOn: its.bool("on"))
                .accessibilityIdentifier("partOn")
        }
        .listRowBackground(Theme.field)
        Section {
            if its.has("pattern") {
                Chips(options: ["one", "two", "heartbeat"], picked: its.text("pattern"), name: Catalog.pattern) { its.put("pattern", .string($0)) }
            }
            if its.has("strength") { LevelRow(title: tr("Сила"), value: its.level("strength"), range: 1...100, percent: true) }
        }
        .listRowBackground(Theme.field)
    }
}

private struct MotionPage: View {
    let its: PartSetter

    var body: some View {
        Section {
            Toggle(tr("Двигаться на сердечко"), isOn: its.bool("on"))
                .accessibilityIdentifier("partOn")
        }
        .listRowBackground(Theme.field)
        Section {
            if its.has("speed") { LevelRow(title: tr("Скорость"), value: its.level("speed"), range: 1...100) }
            if its.has("times") { StepRow(title: tr("Сколько раз"), value: its.int("times"), range: 1...10) { "×\($0)" } }
        }
        .listRowBackground(Theme.field)
    }
}

private struct SwitchPage: View {
    let its: PartSetter

    var body: some View {
        Section {
            Toggle(tr("Включаться на сердечко"), isOn: its.bool("on"))
                .accessibilityIdentifier("partOn")
        }
        .listRowBackground(Theme.field)
        Section {
            if its.has("mode") {
                Chips(options: ["on", "blink"], picked: its.text("mode"), name: Catalog.switchMode) { its.put("mode", .string($0)) }
            }
            if its.has("duration") {
                StepRow(title: tr("На сколько"), value: its.int("duration"), range: 1...600, text: Catalog.seconds_)
            }
        }
        .listRowBackground(Theme.field)
    }
}

private struct ScreenPage: View {
    let its: PartSetter

    var body: some View {
        Section {
            if its.has("brightness") { LevelRow(title: tr("Яркость"), value: its.level("brightness"), range: 1...100, percent: true) }
            if its.has("effect"), let effects = its.part.effects, !effects.isEmpty {
                Chips(options: effects, picked: its.text("effect"), name: { Catalog.effect($0, its.part) }) { its.put("effect", .string($0)) }
            }
        } header: {
            Text(tr("Когда приходит сердечко"))
        }
        .listRowBackground(Theme.field)
        if its.has("idle_view") {
            Section(tr("Между сердечками")) {
                Chips(options: ["clock", "heart", "off"], picked: its.text("idle_view"), name: Catalog.idleView) { its.put("idle_view", .string($0)) }
            }
            .listRowBackground(Theme.field)
        }
        if its.has("sleep_after") {
            Section(tr("Гаснет через")) {
                Chips(options: ["10", "60", "300", "0"], picked: String(its.value("sleep_after").int ?? 60),
                      name: { Catalog.sleepAfter(Int($0) ?? 0) }) { its.put("sleep_after", .int(Int($0) ?? 60)) }
            }
            .listRowBackground(Theme.field)
        }
        if its.has("rotate") {
            Section(tr("Поворот")) {
                Chips(options: ["0", "90", "180", "270"], picked: String(its.value("rotate").int ?? 0),
                      name: { $0 + "°" }) { its.put("rotate", .int(Int($0) ?? 0)) }
            }
            .listRowBackground(Theme.field)
        }
        if its.has("lang") {
            Section {
                Picker(tr("Язык"), selection: Binding(get: { its.text("lang") }, set: { its.put("lang", .string($0)) })) {
                    ForEach(languages, id: \.self) { code in
                        Text(Locale(identifier: code).localizedString(forLanguageCode: code)?.capitalized ?? code).tag(code)
                    }
                }
            }
            .listRowBackground(Theme.field)
        }
    }

    /// The site's languages, and the one the screen has if it is another.
    private var languages: [String] {
        let now = its.text("lang")
        return Strings.languages.contains(now) || now.isEmpty ? Strings.languages : Strings.languages + [now]
    }
}

/// Each gesture can send directly, let the board cycle through favorites, or do nothing.
private struct ButtonPage: View {
    let its: PartSetter

    private var people: [Contact] { its.device.people(of: its.model.contacts) }

    var body: some View {
        ForEach(gestures, id: \.0) { gesture, title in
            Section {
                let target = ButtonTarget(its.value(gesture))
                choice(tr("Кому-нибудь на свете"), picked: target == .anyone, id: gesture + "-anyone") {
                    its.put(gesture, ButtonTarget.anyone.json)
                }
                choice(tr("Одному человеку"), picked: isContact(target), id: gesture + "-contact") {
                    if !isContact(target), let first = people.first { its.put(gesture, ButtonTarget.contact(first.id).json) }
                }
                .disabled(people.isEmpty)
                if case .contact(let id) = target {
                    Picker(tr("Кому"), selection: Binding(get: { id }, set: { its.put(gesture, ButtonTarget.contact($0).json) })) {
                        ForEach(shown(id)) { contact in
                            Text(contact.label).tag(contact.id)
                        }
                    }
                    .accessibilityIdentifier(gesture + "-who")
                }
                if its.part.cyclesFavorites {
                    choice(tr("Перебирать избранных"), picked: target == .favorites, id: gesture + "-favorites",
                           hint: tr("Каждое нажатие выбирает следующего человека. Плата мигает его цветом. Пауза 3 секунды — и сердечко улетит.")) {
                        its.put(gesture, ButtonTarget.favorites.json)
                    }
                }
                choice(tr("Ничего"), picked: target == .nothing, id: gesture + "-nothing") {
                    its.put(gesture, .null)
                }
            } header: {
                Text(title)
            } footer: {
                if gesture == gestures.last?.0 { Text(note) }
            }
            .listRowBackground(Theme.field)
            .disabled(!its.device.sends)
        }
        if its.has("confirm") {
            Section {
                Toggle(tr("Мигнуть, когда улетело"), isOn: its.bool("confirm"))
            }
            .listRowBackground(Theme.field)
        }
    }

    private var gestures: [(String, String)] {
        [("press", tr("Короткое нажатие")), ("long_press", tr("Долгое нажатие")), ("double_press", tr("Двойное нажатие"))]
            .filter { its.has($0.0) }
    }

    private var note: String {
        if !its.device.sends { return tr("Сейчас устройство не отправляет сердечки. Включить можно в «Что делает».") }
        return tr("Выбрать можно из тех, кто в списке устройства («Кто в списке»).")
    }

    private func isContact(_ target: ButtonTarget) -> Bool {
        if case .contact = target { return true }
        return false
    }

    /// The device's people, and the one picked even if the list no longer has them.
    private func shown(_ id: String) -> [Contact] {
        if people.contains(where: { $0.id == id }) { return people }
        return people + its.model.contacts.filter { $0.id == id }
    }

    private func choice(_ title: String, picked: Bool, id: String, hint: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title).foregroundStyle(Theme.ink)
                    Spacer()
                    if picked {
                        Image(systemName: "checkmark").font(.app(15, weight: .bold)).foregroundStyle(Theme.link)
                    }
                }
                if picked, let hint {
                    Text(hint).font(.app(13)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// One of a few: the device's effects, a melody, a pattern.
struct Chips: View {
    let options: [String]
    let picked: String
    let name: (String) -> String
    let pick: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(options, id: \.self) { option in
                Button { pick(option) } label: {
                    Text(name(option))
                        .font(.app(14))
                        .foregroundStyle(option == picked ? Theme.paper : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(option == picked ? Theme.ink : Theme.well, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chip-" + option)
                .accessibilityAddTraits(option == picked ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// A slider as wide as the row, its name over it and, for brightness and the
/// like, the percent.
struct LevelRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var percent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).foregroundStyle(Theme.ink)
                Spacer()
                if percent {
                    Text("\(Int(value))%")
                        .font(.app(15).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            Slider(value: $value, in: range, step: 1)
                .accessibilityLabel(title)
        }
    }
}

/// «Сколько светится − 3 с +».
struct StepRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let text: (Int) -> String

    /// Seconds up to ten minutes: by one at first, then by five, by thirty.
    private var step: Int {
        range.upperBound <= 60 ? 1 : value < 10 ? 1 : value < 60 ? 5 : 30
    }

    var body: some View {
        Stepper(value: Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) }),
                in: range, step: step) {
            HStack {
                Text(title).foregroundStyle(Theme.ink)
                Spacer()
                Text(text(value))
                    .font(.app(15).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}

/// «Кто в списке»: the people the device itself sees, for its screen and
/// its button. Only a filter of what it is shown.
struct DeviceBookView: View {
    @EnvironmentObject var model: AppModel
    let id: String

    private var device: Device? { model.devices.first { $0.id == id } }

    var body: some View {
        Form {
            if let device {
                let book = device.book ?? .all
                Section {
                    row(tr("Все из книги"), picked: book == .all, id: "bookAll") { save(.all) }
                    row(tr("Только близкие"), picked: book == .close, id: "bookClose") { save(.close) }
                    row(tr("Выбранные"), picked: isChosen(book), id: "bookChosen") {
                        if !isChosen(book) { save(.chosen(model.closeContacts.map(\.id))) }
                    }
                } footer: {
                    Text(tr("Этих людей устройство видит: может показать их на экране и отправить им сердечко по кнопке. Остальных оно не знает."))
                }
                .listRowBackground(Theme.field)
                if case .chosen(let ids) = book {
                    Section {
                        ForEach(model.contacts) { contact in
                            row(contact.label, picked: ids.contains(contact.id), id: "bookPerson-" + contact.id) {
                                save(.chosen(ids.contains(contact.id) ? ids.filter { $0 != contact.id } : ids + [contact.id]))
                            }
                        }
                    }
                    .listRowBackground(Theme.field)
                }
            }
        }
        .tint(Theme.link)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(tr("Кто в списке"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func isChosen(_ book: DeviceBook) -> Bool {
        if case .chosen = book { return true }
        return false
    }

    private func save(_ book: DeviceBook) {
        Task { await model.changeDevice(id, DeviceChange(book: book)) }
    }

    private func row(_ title: String, picked: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Theme.ink)
                Spacer()
                if picked {
                    Image(systemName: "checkmark").font(.app(15, weight: .bold)).foregroundStyle(Theme.link)
                }
            }
        }
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    static func line(_ device: Device) -> String {
        switch device.book ?? .all {
        case .all: return tr("все из книги")
        case .close: return tr("близкие")
        case .chosen(let ids): return tr("выбранные: {n}", ["n": String(ids.count)])
        }
    }
}
