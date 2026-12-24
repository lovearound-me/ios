import SwiftUI

/// The whole book: «Рядом» in the order set by hand (drag to change it), the
/// others the most recently signalled first. A tap sends a heart; the
/// pencil opens the person's card.
struct BookView: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: Contact?
    @State private var search = ""

    var body: some View {
        NavigationStack {
            list
                .scrollContentBackground(.hidden)
                .background(Theme.paper)
                .navigationTitle(tr("Книга"))
                .searchable(text: $search, prompt: tr("Найти"))
                .toolbar { bookToolbar }
                .refreshable { await model.reload() }
                .sheet(item: $editing) { contact in
                    NavigationStack { ContactEditor(contact: contact) }
                }
        }
    }

    private var list: some View {
        List {
            if model.contacts.isEmpty && model.loaded {
                EmptyBook()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if !close.isEmpty {
                closeSection
            }
            if !others.isEmpty {
                Section(tr("Остальные")) {
                    ForEach(others) { contact in row(contact) }
                }
            }
            if model.inviteURL != nil {
                shareSection
            }
        }
    }

    private var closeSection: some View {
        Section {
            ForEach(close) { contact in row(contact) }
                .onMove(perform: reorder)
        } header: {
            Text(tr("Рядом"))
        } footer: {
            if search.isEmpty {
                Text(tr("Кружки на главном экране, в этом порядке."))
            }
        }
    }

    private var shareSection: some View {
        Section {
            ShareLink(item: model.shareText) {
                Label(tr("Поделиться своим Love ID"), systemImage: "square.and.arrow.up")
            }
        } footer: {
            Text(tr("Отправь его тем, кто хочет нажимать, когда думает о тебе."))
        }
    }

    /// No `if` around a ToolbarItem: Xcode 16 then finds `toolbar` ambiguous.
    @ToolbarContentBuilder
    private var bookToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if model.closeContacts.count > 1 && search.isEmpty {
                EditButton()
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { model.adding = AppModel.Adding(invite: "") } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel(tr("Добавить по ссылке"))
            .accessibilityIdentifier("bookAdd")
        }
    }

    /// Dragging works on the whole «Рядом» only, not on search results.
    private var reorder: ((IndexSet, Int) -> Void)? {
        guard search.isEmpty else { return nil }
        let model = model
        return { source, destination in model.moveClose(from: source, to: destination) }
    }

    private var close: [Contact] { model.closeContacts.filter(matches) }
    private var others: [Contact] { model.otherContacts.filter(matches) }

    private func matches(_ contact: Contact) -> Bool {
        search.isEmpty || contact.label.localizedStandardContains(search)
    }

    private func row(_ contact: Contact) -> some View {
        HStack(spacing: 14) {
            Button { model.send(contact) } label: {
                HStack(spacing: 14) {
                    PersonCircle(contact: contact, sent: model.justSent == contact.id, size: 40, named: false)
                    Text(contact.label)
                        .font(.app(17))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "heart")
                        .foregroundStyle(Theme.heart)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(contact.label)
            .accessibilityHint(tr("Отправить сердечко"))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("send-\(contact.label)")
            Button { editing = contact } label: {
                Image(systemName: "pencil")
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(tr("Изменить"))
            .accessibilityIdentifier("edit-\(contact.label)")
        }
        .listRowBackground(Theme.field)
        .swipeActions {
            Button(contact.isClose ? tr("Убрать из «Рядом»") : tr("В «Рядом»")) {
                model.setClose(contact, !contact.isClose)
            }
            .tint(Theme.link)
        }
    }
}

/// The twelve colors, six in a row, or four where six would be too close to
/// tap. With an `id`, each has an identifier of its own: «color-2».
struct ColorSwatches: View {
    @Binding var selection: Int
    var id: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rows(6)
            rows(4)
        }
        .padding(.vertical, 2)
    }

    private func rows(_ columns: Int) -> some View {
        VStack(spacing: 4) {
            ForEach(Array(stride(from: 0, to: Palette.all.count, by: columns)), id: \.self) { first in
                HStack(spacing: 0) {
                    ForEach(first..<min(first + columns, Palette.all.count), id: \.self) { index in
                        if index > first { Spacer(minLength: 0) }
                        swatch(index)
                    }
                }
            }
        }
    }

    private func swatch(_ index: Int) -> some View {
        Button { selection = index } label: {
            Circle()
                .fill(Palette.color(index))
                .frame(width: 38, height: 38)
                .overlay {
                    if selection == index {
                        Circle().strokeBorder(Theme.paper, lineWidth: 3).padding(3)
                        Image(systemName: "checkmark")
                            .font(.app(14, weight: .bold))
                            .foregroundStyle(Self.mark(on: Palette.all[index].color))
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Palette.all[index].name)
        .accessibilityIdentifier(id.map { "\($0)-\(index)" } ?? "")
        .accessibilityAddTraits(selection == index ? .isSelected : [])
    }

    /// A check that is seen on the color: white is lost on the light ones.
    private static func mark(on rgb: UInt32) -> Color {
        func linear(_ shift: UInt32) -> Double {
            let c = Double((rgb >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
        return luminance > 0.3 ? Color(hex: 0x2B211D) : .white
    }
}

/// A person's card: the name, the color, «Рядом», their Love ID, removing.
struct ContactEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contact: Contact

    @State private var label: String
    @State private var color: Int
    @State private var close: Bool
    @State private var busy = false
    @State private var problem: String?
    @State private var confirmRemove = false

    init(contact: Contact) {
        self.contact = contact
        _label = State(initialValue: contact.label)
        _color = State(initialValue: contact.color ?? 0)
        _close = State(initialValue: contact.isClose)
    }

    var body: some View {
        Form {
            Section(tr("Имя")) {
                TextField(tr("Например, Мама"), text: $label)
                    .accessibilityIdentifier("contactName")
            }
            Section(tr("Цвет")) {
                ColorSwatches(selection: $color)
            }
            Section {
                Toggle(tr("Рядом"), isOn: $close)
                    .disabled(!contact.isClose && model.closeFull)
            } footer: {
                Text(!contact.isClose && model.closeFull
                     ? tr("Рядом уже 12 человек: сначала убери кого-нибудь.")
                     : tr("Кружок на главном экране."))
            }
            if let link = contact.invite_url {
                // Like one's own Love ID in «Аккаунт»: the link itself, not the name.
                Section {
                    ShareLink(item: link) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: "Love ID")
                                    .foregroundStyle(Theme.ink)
                                Text(link.replacingOccurrences(of: "https://", with: ""))
                                    .font(.app(13))
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(Theme.link)
                        }
                    }
                    .accessibilityLabel(tr("Love ID: {name}", ["name": contact.label]))
                }
            }
            if let problem {
                Section { Text(problem).foregroundStyle(Theme.danger) }
            }
            Section {
                Button(tr("Удалить из книги"), role: .destructive) { confirmRemove = true }
                    .accessibilityIdentifier("removeContact")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(contact.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(tr("Отмена")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Готово"), action: save)
                    .disabled(busy || label.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("saveContact")
            }
        }
        .alert(tr("Удалить из книги?"), isPresented: $confirmRemove) {
            Button(tr("Удалить"), role: .destructive, action: remove)
            Button(tr("Отмена"), role: .cancel) {}
        } message: {
            Text(tr("{name} не узнает об этом.", ["name": contact.label]))
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.updateContact(contact, label: label.trimmingCharacters(in: .whitespaces), color: color, close: close)
                dismiss()
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? tr("Не получилось сохранить")
            }
        }
    }

    private func remove() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.remove(contact)
                dismiss()
            } catch {
                problem = tr("Не получилось удалить")
            }
        }
    }
}

/// «Добавить по ссылке»: the person's Love ID link, a name, a color.
struct AddContactView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var link: String
    @State private var label = ""
    @State private var color: Int?
    @State private var close: Bool?
    @State private var busy = false
    @State private var problem: String?

    init(invite: String) {
        _link = State(initialValue: invite)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(tr("Вставь ссылку, которую тебе прислали"), text: $link, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .lineLimit(1...3)
                        .accessibilityIdentifier("inviteLink")
                    PasteButton(payloadType: String.self) { strings in
                        if let text = strings.first { link = text }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                }
                .foregroundStyle(own ? AnyShapeStyle(Theme.danger) : AnyShapeStyle(.primary))
                .listRowBackground(own ? Theme.dangerSoft : nil)
            } header: {
                Text(tr("Ссылка-приглашение"))
            } footer: {
                if !link.isEmpty && code == nil {
                    Text(tr("Не похоже на ссылку-приглашение")).foregroundStyle(Theme.danger)
                }
            }
            if own {
                ownNote
            }
            Section(tr("Как назовёшь?")) {
                TextField(tr("Например, Мама"), text: $label)
                    .submitLabel(.done)
                    .onSubmit { if ready && !busy { add() } }
                    .accessibilityIdentifier("newName")
                    .opacity(own ? 0.4 : 1)
                    .disabled(own)
            }
            Section(tr("Цвет")) {
                ColorSwatches(selection: Binding(get: { color ?? model.freeColor }, set: { color = $0 }))
                    .opacity(own ? 0.4 : 1)
                    .disabled(own)
            }
            Section {
                Toggle(tr("Рядом"), isOn: Binding(get: { close ?? !model.closeFull }, set: { close = $0 }))
                    .disabled(model.closeFull || own)
                    .opacity(own ? 0.4 : 1)
            } footer: {
                Text(model.closeFull ? tr("Рядом уже 12 человек: сначала убери кого-нибудь.") : tr("Кружок на главном экране."))
            }
            if let problem {
                Section { Text(problem).foregroundStyle(Theme.danger) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(tr("Добавить по ссылке"))
        // Inline, it is cut to «Добавить п…» between the two buttons.
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(tr("Отмена")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Добавить"), action: add)
                    .disabled(!ready || busy)
                    // iOS 26 leaves a toolbar button greyed while the keyboard
                    // is up (a tester typed a name and «Добавить» stayed off
                    // until he tapped elsewhere): a new button each time.
                    .id(ready && !busy)
                    .accessibilityIdentifier("addContact")
            }
        }
        .onAppear {
            // Picked once, so the swatches don't jump while typing.
            if color == nil { color = model.freeColor }
        }
    }

    private var code: String? { AppModel.inviteID(from: link) }

    /// One's own link, pasted (or opened) to add oneself.
    private var own: Bool { code.map { model.isOwn($0) } ?? false }

    /// Under the link when it is one's own: what it is for, a way to send it
    /// instead, and a way out.
    private var ownNote: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.danger)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Это твоя собственная ссылка"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.danger)
                        Text(tr("Отправь её тому, кто будет о тебе думать."))
                            .font(.subheadline)
                    }
                }
                HStack(spacing: 8) {
                    ShareLink(item: model.shareText) {
                        Label(tr("Поделиться"), systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.link)
                    Button(tr("Очистить")) { link = "" }
                        .buttonStyle(.bordered)
                        .tint(Theme.ink)
                }
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(Theme.dangerSoft)
    }

    private var ready: Bool {
        guard code != nil, !own else { return false }
        return !label.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func add() {
        guard let code else { return }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                try await model.addContact(code: code, label: label.trimmingCharacters(in: .whitespaces),
                                           color: color ?? model.freeColor, close: close ?? !model.closeFull)
                dismiss()
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? tr("Не получилось сохранить")
            }
        }
    }
}
