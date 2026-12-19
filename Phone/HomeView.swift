import SwiftUI

/// Variant Б of the mockups, as changed after the first try on a phone
/// (2026-11-19): «Кому-нибудь на свете» is a circle like the others, first
/// in «Рядом», and «＋» ends the circles while there is room for more.
struct HomeView: View {
    @EnvironmentObject var model: AppModel
    /// What iOS allows changes in the Settings app, behind the model's back.
    @ObservedObject private var push = Push.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                banners
                circles
                if model.showsStart {
                    StartCard()
                        .transition(.opacity)
                }
                if !model.contacts.isEmpty {
                    Button { model.tab = .book } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "book.closed")
                                .foregroundStyle(Theme.muted)
                            Text(tr("Вся книга · {n}", ["n": String(model.contacts.count)]))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.app(14, weight: .semibold))
                                .foregroundStyle(Theme.faint)
                        }
                        .font(.app(16))
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        .background(Theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wholeBook")
                }
                if !model.contacts.isEmpty, let link = model.inviteURL {
                    MyLoveIDRow(link: link)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.3), value: model.showsStart)
        }
        .background(Theme.paper.ignoresSafeArea())
        .refreshable { await model.reload() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Theme.heart)
            Text("Love Around")
                .fontWeight(.bold)
                .foregroundStyle(Theme.ink)
        }
        .font(.app(17))
        .frame(height: 40)
    }

    @ViewBuilder private var banners: some View {
        if !model.receiveHere {
            Banner(text: tr("Этот iPhone не получает сердечки."),
                   action: tr("Включить"), symbol: "heart.slash") { model.receiveHere = true }
        } else if model.isPaused {
            Banner(text: tr("{pause}. Сигналы не придут.", ["pause": model.pauseText]),
                   action: tr("Снять паузу"), symbol: "moon.fill") { model.resume() }
        } else if model.isQuiet, let quiet = model.quietHours {
            Banner(text: tr("Тихие часы до {time}: сердечки сейчас не придут.", ["time": quiet.to]),
                   action: nil, symbol: "moon.fill") {}
        }
        if model.notificationsOff {
            Banner(text: tr("Уведомления выключены: сердечки видно, только когда приложение открыто."),
                   action: tr("Включить"), symbol: "bell.slash") { Task { await model.turnOnNotifications() } }
                .accessibilityIdentifier("notificationsOff")
        }
        let toys = model.devices.filter { $0.throughPhone && $0.receives }
        if model.receiveHere, !toys.isEmpty {
            BluetoothBanner(toys: model.toys, names: toys.map(\.name), demoOff: model.demoBluetoothOff)
        }
        let lost = model.lostToShow
        if !lost.isEmpty {
            HidableBanner(text: lostText(lost), action: tr("Открыть"), symbol: "wifi.slash") {
                if lost.count == 1 { model.openDevice(lost[0].id) } else { model.tab = .toys }
            } hide: {
                withAnimation(.easeInOut(duration: 0.25)) { model.hideLost(lost) }
            }
            // By who is in it: the next one doesn't start where this one was swiped to.
            .id(lost.map { "\($0.id) \($0.last_seen_at ?? "")" })
            .transition(.opacity)
        }
        if let telegram = Hints.blockedTelegram(model.devices) {
            Banner(text: tr("Telegram не получает сердечки: бот заблокирован."),
                   action: tr("Открыть"), symbol: "heart.slash") { model.openDevice(telegram.id) }
        }
        if model.offline {
            Banner(text: tr("Нет связи с сервером, сигналы сейчас не приходят. Переподключаемся…"),
                   action: nil, symbol: "wifi.slash") {}
        }
    }

    private func lostText(_ lost: [Device]) -> String {
        if lost.count == 1, let seen = Kinds.date(lost[0].last_seen_at) {
            return tr("Нет связи с «{name}»: последний раз {ago}.", ["name": lost[0].name, "ago": Kinds.ago(seen)])
        }
        return tr("Нет связи с устройствами: {names}.", ["names": lost.map(\.name).joined(separator: ", ")])
    }

    private var circles: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.closeContacts.isEmpty && !model.contacts.isEmpty ? tr("Книга") : tr("Рядом"))
                .font(.app(13, weight: .semibold))
                .foregroundStyle(Theme.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3), spacing: 18) {
                AnyoneCircle()
                ForEach(model.homeCircles) { contact in
                    Button { model.send(contact) } label: {
                        PersonCircle(contact: contact, sent: model.justSent == contact.id)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(contact.label)
                    .accessibilityHint(tr("Отправить сердечко"))
                }
                if !model.closeFull {
                    Button(action: model.addToClose) {
                        AddCircle()
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(tr("Добавить в «Рядом»"))
                    .accessibilityIdentifier("addToClose")
                }
            }
            Text(tr("Кому-нибудь: раз в час сердечко случайному человеку, у которого такие сердечки включены."))
                .font(.app(13))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// «Кому-нибудь на свете»: a signal to one random person, once an hour. A
/// star among the people. Its ring runs round while a heart is on its way,
/// it fills once the server took it, and is dimmed, with the minutes left,
/// while it waits.
struct AnyoneCircle: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var phase
    var size: CGFloat = 76

    var body: some View {
        // Read, so that coming back to the app draws the circle anew: behind,
        // the timeline sleeps, and its next look may be half a minute away.
        let _ = phase
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let wait = model.anyoneWait.minutes()
            let sent = model.justSent == AppModel.anyoneID
            // `limits` may bring the wait before the answer: shown with it, not before.
            let sending = model.sendingAnyone
            let left = sending ? nil : wait.map { tr("через {n} мин", ["n": String($0)]) }
            Button(action: model.sendToAnyone) {
                VStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill(sent ? Theme.star : Theme.star.opacity(0.18))
                        Circle()
                            .strokeBorder(Theme.star.opacity(sending ? 0.25 : 1), lineWidth: 3)
                        if sending { SendingRing() }
                        Image(systemName: "sparkles")
                            .font(.system(size: size * 0.4, weight: .semibold))
                            .foregroundStyle(sent ? Color.white : Theme.star)
                            .symbolEffect(.bounce, value: sent)
                    }
                    .frame(width: size, height: size)
                    .opacity(left != nil && !sent ? 0.5 : 1)
                    .animation(.spring(duration: 0.3), value: sent)
                    VStack(spacing: 1) {
                        Text(tr("Кому-нибудь"))
                            .font(.app(14))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            // The longest text size on an SE: whole, a little smaller.
                            .minimumScaleFactor(0.7)
                        // The line is always there, empty while the star is
                        // ready: a cell that grows after a send leaves the
                        // grid's last row over the hint below it.
                        Text(left ?? " ")
                            .font(.app(12))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .buttonStyle(PressScale())
            .disabled(wait != nil || sending)
            // On the button itself: a new element in its place would read as
            // enabled while it waits.
            .accessibilityLabel(tr("Кому-нибудь на свете"))
            .accessibilityValue(left ?? "")
            .accessibilityIdentifier("anyone")
        }
    }
}

/// A heart to anyone is on its way: a short arc runs round the ring. Turned
/// by the clock and not by an endless animation, whose end the UI tests
/// would wait for.
private struct SendingRing: View {
    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
            Circle()
                .inset(by: 1.5)
                .trim(from: 0, to: 0.28)
                .stroke(Theme.star, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(turn * 360 - 90))
        }
    }
}

/// «＋» after the circles: opens who of the book goes into «Рядом».
struct AddCircle: View {
    var size: CGFloat = 76

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .strokeBorder(Theme.faint.opacity(0.75), style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
                Image(systemName: "plus")
                    .font(.system(size: size * 0.32, weight: .semibold))
                    .foregroundStyle(Theme.muted)
            }
            .frame(width: size, height: size)
            Text(tr("Добавить"))
                .font(.app(14))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
        }
    }
}

/// «＋» among the circles: who of the book goes into «Рядом», or someone new.
struct ChooseCloseView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Button {
                    model.addByLinkNext = true
                    dismiss()
                } label: {
                    Label(tr("Новый человек по ссылке"), systemImage: "link")
                        .font(.app(17, weight: .semibold))
                }
                .accessibilityIdentifier("closeNewByLink")
            }
            .listRowBackground(Theme.field)
            if !model.otherContacts.isEmpty {
                Section {
                    ForEach(model.otherContacts) { contact in
                        HStack(spacing: 14) {
                            PersonCircle(contact: contact, size: 36, named: false)
                            Text(contact.label)
                                .font(.app(17))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Button { model.setClose(contact, true) } label: {
                                Image(systemName: "plus")
                                    .font(.app(15, weight: .bold))
                                    .foregroundStyle(Theme.link)
                                    .frame(width: 34, height: 34)
                                    .background(Theme.heartSoft, in: Circle())
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .disabled(model.closeFull)
                            .accessibilityLabel(tr("Добавить в «Рядом»: {name}", ["name": contact.label]))
                            .accessibilityIdentifier("makeClose-\(contact.label)")
                        }
                    }
                } header: {
                    Text(tr("Из книги"))
                } footer: {
                    Text(model.closeFull
                         ? tr("Рядом уже 12 человек: сначала убери кого-нибудь.")
                         : tr("В «Рядом» {n} из 12.", ["n": String(model.closeContacts.count)]))
                }
                .listRowBackground(Theme.field)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(tr("Добавить в «Рядом»"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Готово")) { dismiss() }
                    .accessibilityIdentifier("closeDone")
            }
        }
    }
}

/// A person's circle: their color as a ring and a tint, the initial inside;
/// filled with a heart for a moment once a signal went.
struct PersonCircle: View {
    let contact: Contact
    var sent = false
    var size: CGFloat = 76
    var named = true

    var body: some View {
        let color = Palette.color(contact.color)
        VStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(sent ? color : color.opacity(0.2))
                Circle()
                    .strokeBorder(color, lineWidth: 3)
                if sent {
                    Image(systemName: "heart.fill")
                        .font(.system(size: size * 0.4))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text(initial)
                        .font(.system(size: size * 0.37, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .frame(width: size, height: size)
            .animation(.spring(duration: 0.3), value: sent)
            if named {
                Text(contact.label)
                    .font(.app(14))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
            }
        }
    }

    private var initial: String {
        contact.label.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "♥"
    }
}

/// «Мой Love ID» under «Вся книга» (variant Б, 2026-11-21): new people
/// found it only in Settings. A tap opens the share sheet, which copies too.
struct MyLoveIDRow: View {
    @EnvironmentObject var model: AppModel
    let link: String

    var body: some View {
        let color = Palette.color(model.myColor)
        ShareLink(item: model.shareText) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(color.opacity(0.2))
                    Circle().strokeBorder(color, lineWidth: 2)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(color)
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Мой Love ID"))
                        .font(.app(16))
                        .foregroundStyle(Theme.ink)
                    Text(link.replacingOccurrences(of: "https://", with: ""))
                        .font(.app(13))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "square.and.arrow.up")
                    .font(.app(17))
                    .foregroundStyle(Theme.link)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture().onEnded { model.openedShare() })
        .accessibilityLabel(tr("Поделиться своим Love ID"))
        .accessibilityIdentifier("homeLoveID")
    }
}

/// Nobody in the book yet: how people get in.
struct EmptyBook: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Добавь людей по их ссылке или поделись своим Love ID."))
                .font(.app(16))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                Button(tr("Добавить по ссылке")) { model.adding = AppModel.Adding(invite: "") }
                    .buttonStyle(WideButton())
                if model.inviteURL != nil {
                    ShareLink(item: model.shareText) {
                        Text(tr("Мой Love ID"))
                    }
                    .buttonStyle(WideButton(filled: false))
                }
            }
        }
        .padding(18)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Bluetooth off while toys get their hearts through this iPhone. It watches
/// the radio itself: the model doesn't pass the toys' changes on. iOS has no
/// way to open Bluetooth's settings from here, so no button.
private struct BluetoothBanner: View {
    @ObservedObject var toys: ToyCenter
    let names: [String]
    let demoOff: Bool

    var body: some View {
        if demoOff || toys.radio == .off {
            Banner(text: names.count == 1 ? tr("Bluetooth выключен: «{name}» не получит сердечко.", ["name": names[0]])
                                          : tr("Bluetooth выключен: игрушки не получат сердечки."),
                   action: nil, symbol: "antenna.radiowaves.left.and.right.slash") {}
        }
    }
}

struct Banner: View {
    let text: String
    let action: String?
    let symbol: String
    let perform: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.muted)
            Text(text)
                .font(.app(14))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Button(action, action: perform)
                    .font(.app(14, weight: .semibold))
            }
        }
        .padding(14)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A banner that can be put away, with its cross or a swipe to either side.
/// The action is under the text: next to the cross it would leave the text
/// half the width.
struct HidableBanner: View {
    let text: String
    let action: String
    let symbol: String
    let perform: () -> Void
    let hide: () -> Void

    private struct Drag {
        /// Settled by the first movement: up or down is the page's scrolling.
        var sideways: Bool?
        var x: CGFloat = 0
    }
    /// Goes back by itself when the finger is up, and when scrolling takes it over.
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.3))) private var drag = Drag()
    /// Swiped out of the screen.
    @State private var away: CGFloat = 0
    /// A swipe that began on a button must not press it when the finger
    /// comes up.
    @State private var swiping = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(Theme.muted)
                VStack(alignment: .leading, spacing: 0) {
                    Text(text)
                        .font(.app(14))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { if !swiping { perform() } } label: {
                        Text(action)
                            .font(.app(14, weight: .semibold))
                            .padding(.top, 8)
                            .padding(.bottom, 14)
                            .padding(.trailing, 14)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("openLost")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 14)
            .padding(.leading, 14)
            Button { if !swiping { hide() } } label: {
                Image(systemName: "xmark")
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("Скрыть подсказку"))
            .accessibilityIdentifier("hideLost")
            // Level with the text's first line.
            .padding(.top, 4)
        }
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .offset(x: drag.x + away)
        .onChange(of: drag.x != 0) { _, moved in
            if moved {
                swiping = true
            } else {
                // After the button has had its say about this touch.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { swiping = false }
            }
        }
        // Next to the page's own gesture, not instead of it: the page scrolls from here too.
        .simultaneousGesture(
            DragGesture(minimumDistance: 15, coordinateSpace: .global)
                .updating($drag) { value, drag, _ in
                    let sideways = drag.sideways ?? (abs(value.translation.width) > abs(value.translation.height))
                    drag.sideways = sideways
                    if sideways { drag.x = value.translation.width }
                }
                .onEnded { value in
                    // Far enough, or fast enough to get there. No more than
                    // there is from «Открыть» to the screen's left edge.
                    let x = value.translation.width, end = value.predictedEndTranslation.width
                    guard abs(x) > abs(value.translation.height), abs(x) > 40, abs(end) > 80, x * end > 0 else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        away = x > 0 ? 600 : -600
                    } completion: {
                        hide()
                    }
                }
        )
    }
}
