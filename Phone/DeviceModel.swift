import Foundation

/// A setup step after the device was made on the server failed, and the
/// device was removed again: a new try needs a new `Idempotency-Key`, or the
/// server would answer with the removed one.
struct MadeAndDropped: LocalizedError {
    let error: Error

    var errorDescription: String? { (error as? LocalizedError)?.errorDescription }
}

extension Device {
    /// The settings, and how far the device is with them, as `other` has them.
    mutating func takeValues(of other: Device) {
        values = other.values
        rev = other.rev
        applied = other.applied
    }
}

/// Device protocol v1 on the model: values and «Пробное сердечко», the steps of a
/// setup over Bluetooth, and the Bluetooth-only toys this phone talks for.
extension AppModel {
    // MARK: Values

    /// A setting changed on a part's page: shown at once, sent a moment
    /// later, so a dragged slider sends once (the server takes 10 a minute
    /// per device). `.null` is back to the default.
    func setValue(_ id: String, _ part: DevicePart, _ setting: String, _ value: JSONValue) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        var values = devices[i].values ?? [:]
        values[part.id, default: [:]][setting] = value == .null ? nil : value
        devices[i].values = values
        if demo != nil {
            demoApply(id)
            return
        }
        unsaved.change(id, part.id, setting, value)
        // What the page shows is no longer what the server has or the device
        // confirmed: without a `rev` it goes to no toy, also after a refusal
        // or a restart, until the server's own values are read.
        devices[i].rev = nil
        devices[i].applied = nil
        sendValues(id, after: 0.6)
    }

    private func sendValues(_ id: String, after seconds: Double) {
        valueWaits[id]?.cancel()
        valueWaits[id] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            // Not this task's own work: a newer change cancels the wait, and
            // must not cancel a request on its way.
            Task { await self.flushValues(id) }
        }
    }

    /// Sends what waits for `id`, one request at a time.
    func flushValues(_ id: String) async {
        guard !unsaved.isSending(id) else {
            sendValues(id, after: 0.3)
            return
        }
        guard let sending = unsaved.take(id) else { return }
        let mark = unsaved.mark
        // Whatever ended it, the next change can be sent.
        defer { if !unsaved.isOver(mark) { unsaved.refused(id) } }
        do {
            let answer = try await api.setDeviceValues(id, sending)
            // Signed out or removed meanwhile: the answer is about nothing here.
            guard isStillHere(id, since: mark) else { return }
            let stale = unsaved.isStale(id, since: mark)
            unsaved.saved(id)
            if stale {
                // The card's other fields may be older than a change to them
                // saved meanwhile: the list knows.
                Task { await loadDevices() }
                return
            }
            let updated = settled(answer)
            replace(updated)
            if updated.throughPhone { writeSettings(updated) }
        } catch where !isStillHere(id, since: mark) {
            // Nothing to say or to send again.
        } catch let error as AuthError where error.endsSession {
            signOut()
        } catch let error as APIError where error.status == 429 {
            // Too many in a minute: the same values, with anything newer, a
            // little later.
            unsaved.retry(id)
            sendValues(id, after: 6)
        } catch {
            unsaved.refused(id)
            show(tr("Не получилось сохранить"), failed: true)
            // Not waited for: a change made meanwhile starts a request of its own.
            Task { await loadDevices() }
        }
    }

    /// Whether the person is still signed in as at `mark`, and has the device.
    private func isStillHere(_ id: String, since mark: UnsavedValues.Mark) -> Bool {
        !unsaved.isOver(mark) && devices.contains { $0.id == id }
    }

    /// The server's `answer` with what was changed here since: no device has
    /// that yet, and the server gave it no `rev`. Without one the values go to
    /// no toy.
    func settled(_ answer: Device) -> Device {
        var out = answer
        out.values = unsaved.onTop(of: out.values, out.id)
        if unsaved.has(out.id) {
            out.rev = nil
            out.applied = nil
        }
        return out
    }

    /// «Пробное сердечко»: a heart on that one device, as it is set now.
    func preview(_ device: Device) async {
        if demo != nil {
            show(tr("Сердечко ушло на устройство"))
            return
        }
        let mark = unsaved.mark
        let refusals = unsaved.refusals(device.id)
        valueWaits[device.id]?.cancel()
        // The heart goes after every change, the one on its way and those
        // behind it, but not long after the tap.
        Task { await flushValues(device.id) }
        let start = Date()
        while unsaved.has(device.id), Date().timeIntervalSince(start) < 8 {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        // Not as the page showed it: the refusal has said so itself.
        if unsaved.isOver(mark) || unsaved.refusals(device.id) != refusals { return }
        if unsaved.has(device.id) {
            show(tr("Не получилось, попробуй ещё раз"), failed: true)
            return
        }
        guard devices.contains(where: { $0.id == device.id }) else { return }
        if device.throughPhone {
            // The server can't reach a toy: this phone shows it itself.
            if toys.send(["type": "preview"], to: device.id) {
                show(tr("Сердечко ушло на устройство"))
            } else {
                show(tr("Игрушки нет рядом с телефоном"), failed: true)
            }
            return
        }
        do {
            try await api.previewDevice(device.id)
            show(tr("Сердечко ушло на устройство"))
        } catch let error as APIError where error.code == "offline" {
            show(tr("Устройство сейчас не в сети"), failed: true)
        } catch let error as APIError where error.code == "no_about" {
            show(tr("Устройство не рассказало, что в нём можно настроить"), failed: true)
        } catch let error as APIError where error.status == 429 {
            // Once a second: the tap before this one is still on its way.
        } catch {
            show(tr("Не получилось, попробуй ещё раз"), failed: true)
        }
    }

    func replace(_ device: Device) {
        if let i = devices.firstIndex(where: { $0.id == device.id }) {
            devices[i] = device
        } else {
            devices.append(device)
        }
    }

    /// A demo's device takes a change at once: the yellow line shows for a
    /// moment, then the green one.
    private func demoApply(_ id: String) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        demoRevision += 1
        let rev = "demo\(demoRevision)"
        devices[i].rev = rev
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            if let j = devices.firstIndex(where: { $0.id == id }), devices[j].rev == rev { devices[j].applied = rev }
        }
    }

    // MARK: Setup over Bluetooth

    /// The Wi-Fi a board was given from this phone: the server never learns
    /// it, so only this phone can show it.
    func wifiName(_ id: String) -> String? {
        (defaults.dictionary(forKey: "deviceWifi") as? [String: String])?[id]
    }

    func rememberWifi(_ id: String, _ ssid: String?) {
        var names = defaults.dictionary(forKey: "deviceWifi") as? [String: String] ?? [:]
        names[id] = ssid
        defaults.set(names, forKey: "deviceWifi")
    }

    /// The board has joined Wi-Fi: only now is it made on the server, so a
    /// wrong password leaves nothing in the account. Its token goes to it
    /// over Bluetooth and is never shown.
    /// `key`: the setup's `Idempotency-Key`, the same for its tries.
    func makeBoard(name: String, about: [String: Any], key: String) async throws -> (Device, String) {
        let wants = (about["wants"] as? [String] ?? ["receive"]).filter { ["receive", "send"].contains($0) }
        if demo != nil {
            var device = Demo.ring(id: UUID().uuidString, name: name)
            device.capabilities = wants
            device.requested_capabilities = wants
            device.online = false
            device.applied = nil
            devices.append(device)
            return (device, "dev_demo_7Hq2kLx9WbN4sP0aZr")
        }
        let (device, token) = try await api.addBluetoothBoard(name: name, capabilities: wants, key: key)
        replace(device)
        return (device, token)
    }

    /// Waits for the board's first connection to the server: `online` in
    /// the list, asked every two seconds (the `sync devices` hint refreshes
    /// the list too). False after `timeout`.
    func waitOnline(_ id: String, timeout: Double = 75) async -> Bool {
        if demo != nil {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if let i = devices.firstIndex(where: { $0.id == id }) {
                devices[i].online = true
                devices[i].applied = devices[i].rev
                devices[i].last_seen_at = ISO8601DateFormatter().string(from: Date())
            }
            return true
        }
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if Task.isCancelled { return false }
            await loadDevices()
            if devices.first(where: { $0.id == id })?.online == true { return true }
        }
        return false
    }

    /// A setup that didn't finish leaves nothing in the account.
    func dropUnfinished(_ id: String) async {
        if demo == nil { try? await api.deleteDevice(id) }
        unsaved.forget(id)
        devices.removeAll { $0.id == id }
        rememberWifi(id, nil)
    }

    /// A Bluetooth-only toy joins: made on the server without a token, its
    /// `about` posted for it, its settings written to it.
    /// `key` as for a board; a failure after the device was made comes as
    /// `MadeAndDropped`.
    func makeToy(name: String, about: [String: Any], peripheral: UUID, key: String) async throws -> Device {
        let wants = (about["wants"] as? [String] ?? ["receive"]).filter { ["receive", "send"].contains($0) }
        if demo != nil {
            let device = Demo.band(id: UUID().uuidString, name: name)
            devices.append(device)
            toys.adopt(peripheral, as: device.id)
            return device
        }
        let device = try await api.addToy(name: name, capabilities: wants, key: key)
        replace(device)
        toys.adopt(peripheral, as: device.id)
        do {
            let settings = try await api.putToyAbout(device.id, about: about)
            keepToyAbout(device.id, about)
            if !settings.isEmpty { toys.send(settings, to: device.id) }
        } catch {
            _ = toys.forget(device.id)
            await dropUnfinished(device.id)
            throw MadeAndDropped(error: error)
        }
        await loadDevices()
        return devices.first { $0.id == device.id } ?? device
    }

    // MARK: Bluetooth-only toys

    func listenToToys() {
        toys.onAbout = { [weak self] device, about in self?.toySaid(device, about) }
        toys.onNear = { [weak self] device in
            guard let self, let it = self.devices.first(where: { $0.id == device }) else { return }
            self.toyContacts[device] = nil  // a new link: the toy gets the list again
            self.writeSettings(it)
        }
        toys.onApplied = { [weak self] device, rev in self?.toyApplied(device, rev) }
        toys.onBattery = { [weak self] device, level in self?.toyBattery(device, level) }
        toys.onPress = { [weak self] device, part, gesture in self?.toyPressed(device, part, gesture) }
        toys.onSignal = { [weak self] device, to in self?.toySignal(device, to) }
    }

    /// The values the server keeps, written to the toy when it is near.
    func writeSettings(_ device: Device) {
        guard device.throughPhone, device.rev != nil else { return }
        // Values the server doesn't have yet are not this `rev`: they go to
        // the toy once saved.
        if !unsaved.has(device.id) { toys.send(device.settingsMessage(), to: device.id) }
        writeContacts(device)
    }

    /// A sending toy with a screen or a cycling button gets the people its
    /// book shows, as the server would give them to a board: only when the
    /// list changed. 40 at most, short labels: a message is 4 KB.
    func writeContacts(_ device: Device) {
        guard device.throughPhone, device.sends, toys.near.contains(device.id),
              (device.about?.parts ?? []).contains(where: { $0.known == .screen || $0.cyclesFavorites }) else { return }
        ToyMessages.writeContacts(device.people(of: contacts), cached: &toyContacts[device.id], rgb: { person in
            let hex = Palette.all[((person.color ?? 0) % Palette.all.count + Palette.all.count) % Palette.all.count].color
            return String(format: "#%06X", hex)
        }) { message in
            toys.send(message, to: device.id)
        }
    }

    /// The book or the people changed: the toys near get the new list.
    func writeContactsToToys() {
        for device in devices where device.throughPhone { writeContacts(device) }
    }

    /// «Отключить»: a toy near forgets the account (ours keep their Bluetooth
    /// keys, so this iPhone can add them again; others may erase them);
    /// either way iOS keeps its own key, which only the person can remove.
    func forgetDevice(_ device: Device) {
        rememberWifi(device.id, nil)
        guard device.throughPhone else { return }
        let mine = toys.isMine(device.id)
        let heard = toys.forget(device.id)
        var abouts = defaults.dictionary(forKey: "toyAbout") as? [String: Data] ?? [:]
        abouts[device.id] = nil
        defaults.set(abouts, forKey: "toyAbout")
        if mine { toyGone = ToyGone(name: device.name, heard: heard) }
    }

    /// A heart came while the app is open: iOS shows no banner then, so it
    /// forwards nothing to a bonded toy, and the app writes the event
    /// itself. The phone's pause and quiet hours hold for its toys.
    func heartForToys() {
        guard demo == nil, receiveHere, !isPaused, !isQuiet else { return }
        let now = Date()
        guard now.timeIntervalSince(lastToyHeart) > 2 else { return }
        lastToyHeart = now
        for device in devices where device.throughPhone && device.receives && toys.near.contains(device.id) {
            toys.send(["type": "event", "event": ["type": "signal", "v": 1]], to: device.id)
        }
    }

    private func keepToyAbout(_ id: String, _ about: [String: Any]) {
        var abouts = defaults.dictionary(forKey: "toyAbout") as? [String: Data] ?? [:]
        abouts[id] = try? JSONSerialization.data(withJSONObject: about, options: [.sortedKeys])
        defaults.set(abouts, forKey: "toyAbout")
    }

    /// The toy says what it is made of at every connect; the server hears
    /// it only when it changed (a new firmware).
    private func toySaid(_ id: String, _ about: [String: Any]) {
        guard demo == nil, signedIn else { return }
        let said = try? JSONSerialization.data(withJSONObject: about, options: [.sortedKeys])
        let kept = (defaults.dictionary(forKey: "toyAbout") as? [String: Data])?[id]
        guard said != kept else { return }
        Task {
            let mark = unsaved.mark
            guard let settings = try? await api.putToyAbout(id, about: about), !unsaved.isOver(mark) else { return }
            keepToyAbout(id, about)
            // A change saved or made meanwhile is newer than this answer, and
            // goes to the toy itself.
            if !settings.isEmpty, !unsaved.isStale(id, since: mark), !unsaved.has(id) { toys.send(settings, to: id) }
            await loadDevices()
        }
    }

    private func toyApplied(_ id: String, _ rev: String) {
        guard let i = devices.firstIndex(where: { $0.id == id }), devices[i].applied != rev else { return }
        // With a change not saved yet, it has only what was before it.
        devices[i].applied = unsaved.has(id) ? nil : rev
        guard demo == nil else { return }
        let battery = devices[i].battery
        Task { try? await api.postToyState(id, rev: rev, battery: battery) }
    }

    /// The battery, when it changed noticeably.
    private func toyBattery(_ id: String, _ level: Int) {
        guard let i = devices.firstIndex(where: { $0.id == id }) else { return }
        if let old = devices[i].battery, abs(old - level) < 5 { return }
        devices[i].battery = level
        guard demo == nil else { return }
        Task { try? await api.postToyState(id, rev: nil, battery: level) }
    }

    /// Forward the toy’s signal and return the status to the board.
    private func toySignal(_ id: String, _ to: Any) {
        guard demo == nil, signedIn, let device = devices.first(where: { $0.id == id }) else { return }
        guard device.sends else {
            toys.send(["type": "sent", "code": 403], to: id)
            return
        }
        Task {
            var code = 202
            do {
                try await api.signal(to: to)
            } catch let error as APIError where error.status != 0 {
                code = error.status
            } catch {
                code = -1
            }
            toys.send(["type": "sent", "code": code], to: id)
        }
    }

    private func toyPressed(_ id: String, _ part: String, _ gesture: String) {
        guard demo == nil, signedIn, let device = devices.first(where: { $0.id == id }), device.sends else { return }
        ToyMessages.toyPressed(device.values, part, gesture) { to in
            Task { try? await api.signal(to: to.any) }
        }
    }
}
