import XCTest

/// Taps through the iPhone app on made-up data (`--demo`, Phone/Demo.swift):
/// nothing signs in or reaches the server. In Russian, as the texts are keyed.
final class PhoneDemoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTapOnACircleSends() {
        let app = XCUIApplication.russian(demo: "home")
        let circle = app.buttons["Аня"]
        XCTAssertTrue(circle.waitForExistence(timeout: 10))
        circle.tap()
        // No line saying so: the app's edges glow in her color, emoji fly.
        let glow = app.element("sentGlow")
        XCTAssertTrue(glow.waitForExistence(timeout: 3))
        XCTAssertEqual(glow.label, "Аня — улетело ♥")
        XCTAssertFalse(app.element("toast").exists)
    }

    func testStarSendsToSomeoneOutThere() {
        let app = XCUIApplication.russian(demo: "home")
        let star = app.element("anyone")
        XCTAssertTrue(star.waitForExistence(timeout: 10))
        star.tap()
        let glow = app.element("sentGlow")
        XCTAssertTrue(glow.waitForExistence(timeout: 3))
        XCTAssertEqual(glow.label, "Кому-нибудь на свете — улетело ✨")
        // Once an hour: the star waits now, with the minutes under it.
        XCTAssertTrue((star.value as? String)?.hasPrefix("через") == true, "\(String(describing: star.value))")
        XCTAssertFalse(star.isEnabled)
    }

    /// «Улетело» only with the server's 202; the socket's `limits` dims and
    /// frees the circle by itself, and changes nothing about the answer.
    func testAnyoneWaitsForTheServer() {
        let app = XCUIApplication.russian(demo: "home", environment: ["LA_ANYONE": "1"])
        let star = app.element("anyone"), went = app.element("went")
        XCTAssertTrue(star.waitForExistence(timeout: 10))
        // Sent from another device, then the server takes it back.
        app.server("limits 1800")
        star.expect("через 30 мин", enabled: false)
        app.server("limits 0")
        star.expect("", enabled: true)

        star.tap()
        star.expect("", enabled: false)
        star.tap()
        XCTAssertEqual(app.element("requests").label, "1")
        // The hour may come before the answer: not shown before «улетело».
        app.server("limits 3600")
        star.expect("", enabled: false)
        XCTAssertEqual(went.label, "went: ")
        app.server("202")
        star.expect("через 60 мин", enabled: false)
        XCTAssertEqual(went.label, "went: Кому-нибудь на свете — улетело ✨")
        XCTAssertFalse(app.element("toast").exists)
        // This socket was opened before the send: its 0 may be older.
        app.server("limits 0")
        star.expect("через 60 мин", enabled: false)
    }

    func testAnyoneLostAndRefused() {
        let app = XCUIApplication.russian(demo: "home", environment: ["LA_ANYONE": "1"])
        let star = app.element("anyone"), went = app.element("went"), toast = app.element("toast")
        XCTAssertTrue(star.waitForExistence(timeout: 10))
        star.tap()
        app.server("lost")
        XCTAssertTrue(toast.waitForExistence(timeout: 3))
        XCTAssertEqual(toast.label, "Не улетело, проверь интернет")
        star.expect("", enabled: true)
        // The answer was lost, but the socket told of the hour.
        star.tap()
        app.server("limits 3600")
        app.server("lost")
        star.expect("через 60 мин", enabled: false)
        app.server("limits 0")
        star.expect("", enabled: true)

        XCTAssertTrue(toast.waitForNonExistence(timeout: 6))
        star.tap()
        app.server("429")
        XCTAssertTrue(toast.waitForExistence(timeout: 3))
        XCTAssertEqual(toast.label, "Кому-нибудь на свете уже улетело в этот час.")
        star.expect("через 25 мин", enabled: false)
        XCTAssertEqual(went.label, "went: ")
    }

    /// With nothing else going on, and at once on coming back to the app.
    func testAnyoneCountsDownByItself() {
        let app = XCUIApplication.russian(demo: "home", environment: ["LA_ANYONE": "1"])
        let star = app.element("anyone")
        XCTAssertTrue(star.waitForExistence(timeout: 10))
        app.server("limits 65")
        star.expect("через 2 мин", enabled: false)
        star.expect("через 1 мин", enabled: false, timeout: 40)

        app.server("limits 8")
        star.expect("через 1 мин", enabled: false)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 8)
        app.activate()
        star.expect("", enabled: true)
    }

    /// «Мой Love ID» under «Вся книга»: one's own link without going to Settings.
    func testOwnLoveIDOnHome() {
        let app = XCUIApplication.russian(demo: "home")
        let row = app.buttons["homeLoveID"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(row.label, "Поделиться своим Love ID")
    }

    /// «＋» after the circles → «Новый человек по ссылке» → the add sheet.
    func testAddByLink() {
        let app = XCUIApplication.russian(demo: "home")
        let plus = app.element("addToClose")
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.tap()
        let byLink = app.element("closeNewByLink")
        XCTAssertTrue(byLink.waitForExistence(timeout: 5))
        byLink.tap()
        let link = app.element("inviteLink")
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        link.typeText("https://lovearound.me/i/HQ7MX-4RT2P")
        app.element("newName").tap()
        app.element("newName").typeText("Катя")
        app.element("addContact").tap()
        // Six of twelve are close, so the new one gets a circle.
        XCTAssertTrue(app.buttons["Катя"].waitForExistence(timeout: 5))
    }

    func testOwnLinkIsRefused() {
        let app = XCUIApplication.russian(demo: "book")
        let add = app.element("bookAdd")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        // The name first: with it empty «Добавить» is off anyway.
        let name = app.element("newName")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Я")
        XCTAssertEqual(name.value as? String, "Я")
        let link = app.element("inviteLink")
        link.tap()
        link.typeText("https://lovearound.me/i/GSSV7-A33HN")
        XCTAssertTrue(app.staticTexts["Это твоя собственная ссылка"].waitForExistence(timeout: 3))
        // iOS 26 reports a greyed-out toolbar button as enabled: tap it and
        // see that nothing happens instead.
        app.element("addContact").tap()
        XCTAssertTrue(link.waitForExistence(timeout: 2), "the sheet closed")
        XCTAssertFalse(app.buttons["Я"].exists)
    }

    /// «＋» after the circles → a «+» by someone from the book → their circle.
    func testPlusCircleMakesSomeoneClose() {
        let app = XCUIApplication.russian(demo: "home")
        XCTAssertFalse(app.buttons["Дима"].waitForExistence(timeout: 3), "Дима starts outside «Рядом»")
        app.element("addToClose").tap()
        let make = app.element("makeClose-Дима")
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        make.tap()
        // Now in «Рядом», so no longer offered.
        XCTAssertTrue(make.waitForNonExistence(timeout: 5))
        app.element("closeDone").tap()
        XCTAssertTrue(app.buttons["Дима"].waitForExistence(timeout: 5))
    }

    /// Settings → «Что делает»: off, and the home screen says so, with a way
    /// back on.
    func testReceiveHereOff() {
        let app = XCUIApplication.russian(demo: "settings")
        let does = app.element("settingsDoes")
        XCTAssertTrue(does.waitForExistence(timeout: 10))
        does.tap()
        let receive = app.switches["receiveHere"]
        XCTAssertTrue(receive.waitForExistence(timeout: 5))
        XCTAssertEqual(receive.value as? String, "1")
        let knob = receive.switches.firstMatch
        (knob.exists ? knob : receive).tap()
        XCTAssertEqual(receive.value as? String, "0")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("settingsWho").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("settingsWho").label.contains("Не принимает сердечки"), app.element("settingsWho").label)
        XCTAssertFalse(app.element("pause").isEnabled)
        app.openTab("Сердечки")
        let banner = app.staticTexts["Этот iPhone не получает сердечки."]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        app.buttons["Включить"].tap()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
    }

    /// Settings → «Уведомление»: the pick is checked, and the row says it.
    func testNotifyLookPicks() {
        let app = XCUIApplication.russian(demo: "settings")
        let row = app.element("settingsLook")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Волна сердечек"), row.label)
        row.tap()
        let three = app.element("look-three")
        XCTAssertTrue(three.waitForExistence(timeout: 5))
        XCTAssertFalse(three.isSelected)
        three.tap()
        XCTAssertTrue(three.isSelected)
        XCTAssertFalse(app.element("look-many").isSelected)
        // «Со словами»: the words come after the emoji in the sample.
        let words = app.switches["notifyWords"]
        XCTAssertEqual(words.value as? String, "0")
        let knob = words.switches.firstMatch
        (knob.exists ? knob : words).tap()
        XCTAssertEqual(words.value as? String, "1")
        XCTAssertTrue(app.element("notifySample").label.hasSuffix("Кто-то думает о тебе"), app.element("notifySample").label)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Три сердечка · со словами"), row.label)
    }

    /// Settings → «Кто может достучаться» → «Тихие часы»: the times show,
    /// and the row says when.
    func testQuietHoursOnThisIPhone() {
        let app = XCUIApplication.russian(demo: "settings")
        let row = app.element("settingsWho")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("круглые сутки"), row.label)
        row.tap()
        let quiet = app.switches["quietHours"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 5))
        let knob = quiet.switches.firstMatch
        (knob.exists ? knob : quiet).tap()
        XCTAssertTrue(app.element("quietFrom").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("тихо 23:00–08:00"), row.label)
    }

    func testBookMakesSomeoneClose() {
        let app = XCUIApplication.russian(demo: "home")
        XCTAssertFalse(app.buttons["Ваня"].waitForExistence(timeout: 3), "Ваня starts outside «Рядом»")
        app.openTab("Книга")
        let edit = app.element("edit-Ваня")
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let close = app.switches["Рядом"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        // A Toggle's own switch sits inside it: a tap on the row's middle may miss it.
        let knob = close.switches.firstMatch
        (knob.exists ? knob : close).tap()
        XCTAssertEqual(close.value as? String, "1")
        app.element("saveContact").tap()
        app.openTab("Сердечки")
        XCTAssertTrue(app.buttons["Ваня"].waitForExistence(timeout: 5))
    }

    func testBoardGetsAToken() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        app.openConnect()
        let add = app.element("addBoard")
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let name = app.element("boardName")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Лампа")
        app.element("createBoard").tap()
        XCTAssertTrue(app.element("boardToken").waitForExistence(timeout: 5))
    }

    func testPairByCode() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        app.openConnect()
        let pair = app.element("pairByCode")
        XCTAssertTrue(pair.waitForExistence(timeout: 5))
        pair.tap()
        let code = app.element("pairCode")
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("482913")
        let confirm = app.element("confirmPairing")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Подключено"].waitForExistence(timeout: 5))
    }

    /// Setup over Bluetooth, on a made-up board: what it is and wants, its
    /// Wi-Fi, then its card with a row per part.
    func testBluetoothBoardSetup() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        app.openConnect()
        app.element("connectNearby").tap()
        let board = app.element("nearbyBoard")
        XCTAssertTrue(board.waitForExistence(timeout: 10))
        board.tap()
        let next = app.element("confirmDevice")
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Получать сердечки"].exists)
        XCTAssertTrue(app.staticTexts["Отправлять сердечки"].exists)
        next.tap()
        // The strongest network is picked; a wrong password comes back here
        // and leaves nothing in the account.
        app.typeWifiPassword("87654321")
        app.element("wifiConnect").tap()
        XCTAssertTrue(app.staticTexts["Пароль не подошёл. Проверь его и попробуй ещё раз."].waitForExistence(timeout: 10))
        app.typeWifiPassword("12345678", clearing: 8)
        app.element("wifiConnect").tap()
        let setUp = app.element("connectSetUp")
        XCTAssertTrue(setUp.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Вышло на связь"].exists)
        setUp.tap()
        XCTAssertTrue(app.element("part-ring").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("part-btn").exists)
        XCTAssertTrue(app.element("deviceHeader").label.contains("В сети"), app.element("deviceHeader").label)
    }

    /// A board that can do both asks which; through this iPhone, it becomes
    /// a toy the phone talks for, with no Wi-Fi step at all.
    func testBoardThroughPhone() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        app.openConnect()
        app.element("connectNearby").tap()
        let board = app.element("nearbyBoard")
        XCTAssertTrue(board.waitForExistence(timeout: 10))
        board.tap()
        let next = app.element("confirmDevice")
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Как ему связываться"].exists)
        XCTAssertEqual(next.label, "Дальше: Wi-Fi")
        app.element("linkPhone").tap()
        XCTAssertEqual(next.label, "Подключить")
        next.tap()
        let done = app.element("connectDone")
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Настройки записаны в устройство"].exists)
        XCTAssertFalse(app.element("wifiConnect").exists)
    }

    /// A toy without Wi-Fi: the note about this iPhone first, then its card,
    /// where who can reach it is the phone's to say.
    func testBluetoothToySetup() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        app.openConnect()
        app.element("connectNearby").tap()
        let toy = app.element("nearbyToy")
        XCTAssertTrue(toy.waitForExistence(timeout: 10))
        toy.tap()
        let understood = app.element("toyNoticeNext")
        XCTAssertTrue(understood.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Уведомления Love Around на iPhone включены"].exists)
        understood.tap()
        let connect = app.element("confirmDevice")
        XCTAssertTrue(connect.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Отправлять сердечки"].exists)
        connect.tap()
        let setUp = app.element("connectSetUp")
        XCTAssertTrue(setUp.waitForExistence(timeout: 10))
        setUp.tap()
        XCTAssertTrue(app.element("part-buzz").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("deviceWhoPhone").exists)
        XCTAssertFalse(app.element("deviceWho").exists)
    }

    /// A part's page: a new color reaches the device and is in the card's
    /// line. How fast and how long is the device's own business.
    func testLightColor() {
        let app = XCUIApplication.russian(demo: "light")
        let row = app.buttons["color"], blue = app.element("color-2")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("appliedLine").exists)
        XCTAssertEqual(row.label, "Цвет")
        XCTAssertEqual(row.value as? String, "Розовый")
        XCTAssertFalse(blue.exists)
        XCTAssertFalse(app.staticTexts["Скорость"].exists)
        XCTAssertFalse(app.staticTexts["Сколько светится"].exists)
        row.tap()
        XCTAssertTrue(blue.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(blue.frame.width, 44)
        XCTAssertGreaterThanOrEqual(blue.frame.height, 44)
        app.element("colorRandom").tap()
        XCTAssertEqual(row.value as? String, "Случайный цвет")
        blue.tap()
        XCTAssertTrue(blue.isSelected)
        XCTAssertEqual(row.value as? String, "Голубой")
        // «Передаём устройству…» is up for under a second: too short to catch.
        XCTAssertTrue(app.element("appliedLine").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let light = app.element("part-ring")
        XCTAssertTrue(light.waitForExistence(timeout: 5))
        XCTAssertTrue(light.label.contains("голубой · сердцебиение · 60%"), light.label)
    }

    /// A rainbow has its own colors: none to pick, and the card names none.
    /// Not shining on a heart at all, the light has nothing to set but that.
    func testLightEffects() {
        let app = XCUIApplication.russian(demo: "light")
        let row = app.buttons["color"], rainbow = app.element("chip-rainbow"), glow = app.element("chip-glow")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("chip-heartbeat").isSelected)
        rainbow.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.sliders["Яркость"].exists)
        glow.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Розовый")
        rainbow.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))

        let on = app.element("partOn").switches.firstMatch
        on.tap()
        XCTAssertTrue(rainbow.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.sliders["Яркость"].exists)
        XCTAssertTrue(app.element("nightLight").exists)
        on.tap()
        XCTAssertTrue(rainbow.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let light = app.element("part-ring")
        XCTAssertTrue(light.waitForExistence(timeout: 5))
        XCTAssertTrue(light.label.contains("радуга · 60%"), light.label)
        XCTAssertFalse(light.label.contains("розовый"), light.label)
    }

    /// The night light's own color, picked the same way: only while it is on,
    /// apart from the heart's color and from its own brightness; off and on
    /// again, it is as it was.
    func testNightLightColor() {
        let app = XCUIApplication.russian(demo: "light")
        XCTAssertTrue(app.buttons["color"].waitForExistence(timeout: 10))
        let night = app.scrolledTo("nightLight").switches.firstMatch
        let row = app.buttons["nightColor"], honey = app.element("nightColor-5")
        XCTAssertFalse(row.exists)
        night.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertEqual(row.label, "Цвет ночника")
        XCTAssertEqual(row.value as? String, "Розовый")
        XCTAssertFalse(honey.exists)
        let level = app.sliders["Яркость ночника"]
        level.adjust(toNormalizedSliderPosition: 0.6)
        let brightness = level.value as? String

        row.tap()
        // The circles come into view by themselves, over the button.
        let last = app.element("nightColor-11")
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(last.frame.maxY, app.element("partPreview").frame.minY)
        XCTAssertTrue(app.element("nightColor-1").isSelected)
        XCTAssertFalse(app.element("nightColorRandom").exists)
        // Several can be tried: a choice doesn't fold the circles.
        for (i, name) in [(2, "Голубой"), (5, "Медовый")] {
            app.element("nightColor-\(i)").tap()
            XCTAssertTrue(app.element("nightColor-\(i)").isSelected)
            XCTAssertEqual(row.value as? String, name)
        }
        XCTAssertFalse(app.element("nightColor-1").isSelected)
        row.tap()
        XCTAssertTrue(honey.waitForNonExistence(timeout: 5))
        XCTAssertEqual(level.value as? String, brightness)

        night.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        night.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.value as? String, "Медовый")
        XCTAssertFalse(honey.exists)
        app.swipeUp()
        XCTAssertEqual(level.value as? String, brightness)
        app.swipeDown()
        XCTAssertEqual(app.buttons["color"].value as? String, "Розовый")
    }

    /// A color set elsewhere that is none of the twelve: no circle is marked,
    /// and VoiceOver hears its number.
    /// An effect of the device's own goes by the name it gave, and one in its
    /// own colors offers none.
    func testLightOfItsOwn() {
        let app = XCUIApplication.russian(demo: "lightNight")
        let heart = app.buttons["color"], fire = app.element("chip-campfire")
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        XCTAssertEqual(fire.label, "Костёр")
        fire.tap()
        XCTAssertTrue(heart.waitForNonExistence(timeout: 5))
        _ = app.scrolledTo("nightLight")
        app.swipeUp()
        let row = app.buttons["nightColor"]
        XCTAssertEqual(row.label, "Цвет ночника")
        XCTAssertEqual(row.value as? String, "#2040FF")
        row.tap()
        XCTAssertTrue(app.element("nightColor-11").waitForExistence(timeout: 5))
        for i in 0..<12 { XCTAssertFalse(app.element("nightColor-\(i)").isSelected) }
    }

    /// A button's press: to someone out there, to one person of the
    /// device's list, or nothing.
    func testButtonTargets() {
        let app = XCUIApplication.russian(demo: "button")
        let nothing = app.element("press-nothing")
        XCTAssertTrue(nothing.waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("press-anyone").isSelected)
        XCTAssertTrue(app.element("long_press-who").exists)
        let favorites = app.element("press-favorites")
        let hint = "Каждое нажатие выбирает следующего человека. Плата мигает его цветом. Пауза 3 секунды — и сердечко улетит."
        XCTAssertFalse(favorites.label.contains(hint))
        favorites.tap()
        XCTAssertTrue(favorites.isSelected)
        XCTAssertTrue(favorites.label.contains(hint))
        XCTAssertFalse(app.element("long_press-favorites").label.contains(hint))
        nothing.tap()
        XCTAssertTrue(nothing.isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        let button = app.element("part-btn")
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(button.label.contains("ничего · долго: Аня"), button.label)
    }

    /// A tester without hardware: «Посмотреть на примере» opens the app on
    /// a made-up account over the real one, with a board and a toy to connect.
    func testSampleWalk() {
        let app = XCUIApplication.russian(demo: "toys", environment: ["LA_SAMPLE": "1"])
        app.openTab("Устройства")
        app.openConnect()
        app.element("connectNearby").tap()
        let open = app.element("openSample")
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        let close = app.element("closeSample")
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        // The screens under the example are still in the tree, with the
        // same ids.
        app.top("connectDevice").tap()
        app.top("connectNearby").tap()
        XCTAssertTrue(app.top("nearbyBoard").waitForExistence(timeout: 10))
        app.top("nearbyToy").tap()
        app.top("toyNoticeNext").tap()
        let connect = app.top("confirmDevice")
        XCTAssertTrue(connect.waitForExistence(timeout: 10))
        connect.tap()
        let setUp = app.top("connectSetUp")
        XCTAssertTrue(setUp.waitForExistence(timeout: 10))
        setUp.tap()
        XCTAssertTrue(app.top("part-buzz").waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
    }

    /// A device that never said what it is made of keeps the plain card,
    /// with one line about it.
    func testDeviceWithoutPartsSaysSo() {
        let app = XCUIApplication.russian(demo: "device")
        XCTAssertTrue(app.element("deviceWho").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Устройство не рассказало, что в нём можно настроить"].exists)
        XCTAssertFalse(app.element("devicePreview").exists)
    }

    /// The QR on a watch or a lamp opens the pairing with its digits in.
    /// The https form (lovearound.me/login/devices#…) takes the site's
    /// apple-app-site-association, so here it's the app's own scheme.
    func testPairLinkOpensPairing() {
        let app = XCUIApplication.russian(demo: "home")
        XCTAssertTrue(app.element("anyone").waitForExistence(timeout: 10))
        app.open(URL(string: "lovearound://pair/482913")!)
        // iOS 18 may ask first: «Открыть в “Love Around”?».
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Открыть", "Open"] {
            let open = springboard.buttons[title]
            if open.waitForExistence(timeout: 2) {
                open.tap()
                break
            }
        }
        let code = app.element("pairCode")
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertEqual(code.value as? String, "482913")
        XCTAssertTrue(app.element("confirmPairing").waitForExistence(timeout: 5))
    }

    /// A device's card: who can reach it. Quiet hours off shows at once in
    /// the summary.
    func testDeviceCardQuietHoursOff() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        let lamp = app.scrolledTo("device-d2")
        XCTAssertTrue(lamp.waitForExistence(timeout: 5))
        lamp.tap()
        let who = app.element("deviceWho")
        XCTAssertTrue(who.waitForExistence(timeout: 5))
        XCTAssertTrue(who.label.contains("тихо 23:00–08:00"), who.label)
        who.tap()
        let quiet = app.switches["quietHours"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 5))
        XCTAssertEqual(quiet.value as? String, "1")
        XCTAssertTrue(app.element("quietFrom").exists)
        let knob = quiet.switches.firstMatch
        (knob.exists ? knob : quiet).tap()
        XCTAssertEqual(quiet.value as? String, "0")
        XCTAssertFalse(app.element("quietFrom").waitForExistence(timeout: 1))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(who.waitForExistence(timeout: 5))
        XCTAssertTrue(who.label.contains("круглые сутки"), who.label)
    }

    /// Everything off is fine: the device stays and does nothing.
    func testDeviceCanDoNothing() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        let watch = app.scrolledTo("device-d1")
        XCTAssertTrue(watch.waitForExistence(timeout: 5))
        watch.tap()
        let does = app.element("deviceDoes")
        XCTAssertTrue(does.waitForExistence(timeout: 5))
        does.tap()
        for id in ["doesReceive", "doesSend"] {
            let toggle = app.switches[id]
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            let knob = toggle.switches.firstMatch
            (knob.exists ? knob : toggle).tap()
            XCTAssertEqual(toggle.value as? String, "0", id)
        }
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(does.waitForExistence(timeout: 5))
        XCTAssertTrue(does.label.contains("Ничего не делает"), does.label)
    }

    /// A paired lamp asked only to receive: sending can't be switched on.
    func testPairedDeviceKeepsToWhatItAskedFor() {
        let app = XCUIApplication.russian(demo: "deviceDoes")
        let send = app.switches["doesSend"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertFalse(send.isEnabled)
        XCTAssertTrue(app.switches["doesReceive"].isEnabled)
    }

    /// A board's new token: asked first, then shown once.
    func testBoardGetsANewToken() {
        let app = XCUIApplication.russian(demo: "deviceBoard")
        let new = app.element("newToken")
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.tap()
        let issue = app.alerts.buttons["Выпустить"]
        XCTAssertTrue(issue.waitForExistence(timeout: 5))
        issue.tap()
        XCTAssertTrue(app.element("newTokenValue").waitForExistence(timeout: 5))
        app.element("tokenDone").tap()
        XCTAssertTrue(new.waitForExistence(timeout: 5))
    }

    func testRenameDevice() {
        let app = XCUIApplication.russian(demo: "deviceBoard")
        let name = app.element("deviceName")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        let field = app.textFields["deviceNameField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.clearAndType("Кнопка у кровати")
        app.element("saveName").tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.label.contains("Кнопка у кровати"), name.label)
    }

    /// The screen before iOS's own question about notifications: «Не
    /// сейчас» closes it and the circles are there.
    func testNotifyIntroCloses() {
        let app = XCUIApplication.russian(demo: "notifyIntro")
        let later = app.element("notifyIntroLater")
        XCTAssertTrue(later.waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("notifyIntroAllow").exists)
        later.tap()
        XCTAssertTrue(later.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Аня"].isHittable)
    }

    /// «Как это работает» comes over the app after the first sign-in, and
    /// «Начать» leaves the circles.
    func testHowItWorksCloses() {
        let app = XCUIApplication.russian(demo: "how")
        let start = app.element("howClose")
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertEqual(start.label, "Начать")
        XCTAssertTrue(app.staticTexts["Как это работает"].exists)
        start.tap()
        XCTAssertTrue(start.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Аня"].isHittable)
    }

    /// The same page stays in Настройки for later.
    func testHowItWorksFromSettings() {
        let app = XCUIApplication.russian(demo: "settings")
        let row = app.element("settingsHow")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let close = app.element("howClose")
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertEqual(close.label, "Понятно")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
    }

    /// «С чего начать» with nobody in the book: both ways in are there, and
    /// the card stays, one step done, once somebody is added.
    func testStartCardLeadsToTheFirstPerson() {
        let app = XCUIApplication.russian(demo: "empty")
        let add = app.element("startAdd")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("startShare").exists)
        XCTAssertNotEqual(app.element("startStep2").value as? String, "Готово")
        add.tap()
        let link = app.element("inviteLink")
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        link.typeText("https://lovearound.me/i/HQ7MX-4RT2P")
        app.element("newName").tap()
        app.element("newName").typeText("Катя")
        app.element("addContact").tap()
        XCTAssertTrue(app.buttons["Катя"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.element("startStep2").value as? String, "Готово")
        XCTAssertFalse(add.exists)
    }

    /// The first heart to someone in the book is the last step: the card
    /// goes.
    func testStartCardGoesAfterTheFirstHeart() {
        let app = XCUIApplication.russian(demo: "start")
        let step = app.element("startStep3")
        XCTAssertTrue(step.waitForExistence(timeout: 10))
        XCTAssertEqual(app.element("startStep1").value as? String, "Готово")
        XCTAssertFalse(app.element("startShare").exists)
        app.buttons["Аня"].tap()
        XCTAssertTrue(app.element("sentGlow").waitForExistence(timeout: 3))
        XCTAssertTrue(step.waitForNonExistence(timeout: 5))
    }

    /// «Нет связи с …» goes with its cross, the other hints stay, and
    /// «Устройства» still says the lamp is out of touch.
    func testLostHintGoesWithItsCross() {
        let app = XCUIApplication.russian(demo: "hints")
        let cross = app.buttons["hideLost"]
        XCTAssertTrue(cross.waitForExistence(timeout: 10))
        XCTAssertEqual(cross.label, "Скрыть подсказку")
        XCTAssertTrue(app.lostHint.exists)
        cross.tap()
        XCTAssertTrue(app.lostHint.waitForNonExistence(timeout: 5))
        XCTAssertFalse(cross.exists)
        XCTAssertTrue(app.staticTexts["Telegram не получает сердечки: бот заблокирован."].exists)
        app.openTab("Устройства")
        let lamp = app.scrolledTo("device-d2")
        XCTAssertTrue(lamp.waitForExistence(timeout: 5))
        XCTAssertFalse(lamp.label.contains("● в сети"), lamp.label)
    }

    /// The page scrolls from the hint as from anywhere; a swipe to the left
    /// puts it away, even from «Открыть», which isn't pressed by it.
    func testLostHintScrollsAndGoesWithASwipe() {
        let app = XCUIApplication.russian(demo: "hints")
        XCTAssertTrue(app.lostHint.waitForExistence(timeout: 10))
        let before = app.lostHint.frame.minY
        app.lostHint.swipeUp(velocity: .slow)
        XCTAssertTrue(app.lostHint.exists)
        XCTAssertLessThan(app.lostHint.frame.minY, before - 30)
        app.swipeDown()
        let open = app.buttons["openLost"]
        XCTAssertTrue(open.isHittable)
        let start = open.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -95, dy: 5)))
        XCTAssertTrue(app.lostHint.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.element("anyone").exists, "still the home screen")
    }

    /// To the right too; a short nudge brings it back, and «Открыть» opens the lamp's card.
    func testLostHintNudgedSwipedRightAndOpened() {
        let app = XCUIApplication.russian(demo: "hints")
        XCTAssertTrue(app.lostHint.waitForExistence(timeout: 10))
        let middle = app.lostHint.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 50, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertFalse(app.lostHint.waitForNonExistence(timeout: 2))
        app.buttons["openLost"].tap()
        XCTAssertTrue(app.element("deviceHeader").waitForExistence(timeout: 5))
        app.openTab("Сердечки")
        XCTAssertTrue(app.lostHint.waitForExistence(timeout: 5))
        app.lostHint.swipeRight()
        XCTAssertTrue(app.lostHint.waitForNonExistence(timeout: 5))
    }

    /// «Устройства» in two groups: the apps first, with their own status.
    func testDeviceListHasTwoGroups() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        let mac = app.element("device-a3")
        XCTAssertTrue(mac.waitForExistence(timeout: 5))
        XCTAssertTrue(mac.label.contains("Mac · ● в сети"), mac.label)
        XCTAssertTrue(app.element("device-a2").label.contains("на паузе до"), app.element("device-a2").label)
        XCTAssertTrue(app.element("device-a6").label.contains("Не принимает: бот заблокирован"))
        XCTAssertTrue(app.staticTexts["Приложения"].exists)
        XCTAssertTrue(app.staticTexts["Входят под твоим аккаунтом, токена у них нет."].exists)
    }

    /// A phone's card: its pause is said, not changed; hearts, who, the
    /// name; it is taken off the list, not disconnected.
    func testPhoneCardShowsThePause() {
        let app = XCUIApplication.russian(demo: "devicePaused")
        let header = app.element("deviceHeader")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertTrue(header.label.contains("снять можно на нём"), header.label)
        XCTAssertTrue(app.switches["deviceReceive"].exists)
        XCTAssertTrue(app.element("deviceWho").exists)
        XCTAssertFalse(app.element("deviceDoes").exists)
        XCTAssertFalse(app.element("newToken").exists)
        let remove = app.element("removeDevice")
        XCTAssertEqual(remove.label, "Убрать из списка")
        remove.tap()
        XCTAssertTrue(app.alerts["Убрать «iPhone» из списка?"].waitForExistence(timeout: 5))
    }

    /// This iPhone's own device: «это устройство», and nothing to remove it.
    func testOwnDeviceHasNoRemoval() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        let own = app.element("device-a0")
        XCTAssertTrue(own.waitForExistence(timeout: 5))
        XCTAssertTrue(own.label.contains("iPhone · это устройство"), own.label)
        own.tap()
        XCTAssertTrue(app.switches["deviceReceive"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.element("removeDevice").exists)
    }

    /// A computer stops getting hearts with one switch.
    func testComputerReceiveOff() {
        let app = XCUIApplication.russian(demo: "deviceComputer")
        let receive = app.switches["deviceReceive"]
        XCTAssertTrue(receive.waitForExistence(timeout: 10))
        XCTAssertEqual(receive.value as? String, "1")
        let knob = receive.switches.firstMatch
        (knob.exists ? knob : receive).tap()
        XCTAssertEqual(receive.value as? String, "0")
        XCTAssertTrue(app.element("deviceHeader").label.contains("в сети"))
    }

    /// Telegram with the bot blocked says so, and is unlinked.
    func testTelegramBlockedAndUnlink() {
        let app = XCUIApplication.russian(demo: "deviceTelegram")
        let header = app.element("deviceHeader")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertTrue(header.label.contains("Бот заблокирован"), header.label)
        app.element("removeDevice").tap()
        XCTAssertTrue(app.alerts["Отвязать Telegram?"].waitForExistence(timeout: 5))
    }

    /// A watch: never «в сети», its book, no token.
    func testWatchCard() {
        let app = XCUIApplication.russian(demo: "deviceWatch")
        let header = app.element("deviceHeader")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertTrue(header.label.contains("сердечки приходят уведомлением"), header.label)
        XCTAssertTrue(app.element("deviceBook").exists)
        XCTAssertTrue(app.element("deviceDoes").exists)
        XCTAssertFalse(app.element("newToken").exists)
        XCTAssertTrue(app.staticTexts["Вернуть их можно по коду с экрана часов."].exists)
    }

    /// Nothing promises what isn't there yet, and the pages about privacy
    /// and help are a tap away.
    func testNoComingSoonAndPagesAreLinked() {
        let app = XCUIApplication.russian(demo: "toys")
        app.openTab("Устройства")
        XCTAssertTrue(app.scrolledTo("device-d2").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["скоро"].exists)
        app.openTab("Настройки")
        XCTAssertTrue(app.element("settingsPrivacy").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("settingsHelp").exists)
    }

    /// The email form checks what it can before asking Firebase: nothing
    /// here reaches the network.
    func testEmailFormChecksFirst() {
        let app = XCUIApplication.russian(demo: "signin")
        XCTAssertTrue(app.element("googleSignIn").waitForExistence(timeout: 10))
        app.element("emailSignIn").tap()
        let submit = app.buttons["emailSubmit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()
        let note = app.element("emailNote")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Введи почту")
        let email = app.textFields["email"]
        email.tap()
        email.typeText("anna.example.com")
        submit.tap()
        XCTAssertEqual(note.label, "Проверь адрес почты")
        app.buttons["Отмена"].tap()
        XCTAssertTrue(app.element("googleSignIn").waitForExistence(timeout: 5))
    }

    func testSignOut() {
        let app = XCUIApplication.russian(demo: "settings")
        app.signOut()
        XCTAssertTrue(app.element("signInScreen").waitForExistence(timeout: 5))
    }
}

extension XCUIApplication {
    static func russian(demo: String? = nil, environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (demo.map { ["--demo", $0] } ?? []) + ["-AppleLanguages", "(ru)", "-AppleLocale", "ru"]
        app.launchEnvironment = environment
        app.launch()
        return app
    }

    /// What the made-up server says next (`LA_ANYONE`, Phone/Demo.swift).
    func server(_ words: String) {
        element("server \(words)").tap()
    }

    /// The text of «Нет связи с …» (demo `hints`).
    var lostHint: XCUIElement {
        staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Нет связи с «Котик на полке»")).firstMatch
    }

    func element(_ id: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The element with this id that can be tapped: the one on top when a
    /// screen covers another that has the same ids.
    func top(_ id: String, timeout: TimeInterval = 10) -> XCUIElement {
        let all = descendants(matching: .any).matching(identifier: id)
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let found = all.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) { return found }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return all.firstMatch
    }

    /// A row further down «Устройства»: the list makes rows only as they
    /// come on screen.
    func scrolledTo(_ id: String) -> XCUIElement {
        let row = element(id)
        _ = row.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(row.exists && row.isHittable) {
            swipeUp()
        }
        return row
    }

    /// «Устройства» → «Подключить устройство»: the three ways in, under
    /// the list of devices.
    func openConnect() {
        let connect = element("connectDevice")
        for _ in 0..<6 where !(connect.exists && connect.isHittable) {
            swipeUp()
        }
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        connect.tap()
    }

    /// Shown, not as dots: typing into a secure field drops characters.
    func typeWifiPassword(_ text: String, clearing old: Int = 0) {
        let shown = buttons["Показать пароль"]
        XCTAssertTrue(shown.waitForExistence(timeout: 10))
        shown.tap()
        let field = textFields["wifiPassword"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old) + text)
        buttons["Скрыть пароль"].tap()
    }

    func openTab(_ name: String) {
        let inBar = tabBars.buttons[name]
        if inBar.waitForExistence(timeout: 5) {
            inBar.tap()
        } else {
            buttons[name].firstMatch.tap()
        }
    }

    /// Settings → «Аккаунт» → «Выйти» → the alert's «Выйти».
    func signOut() {
        openTab("Настройки")
        let account = element("settingsAccount")
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        account.tap()
        let signOut = element("signOut")
        for _ in 0..<6 where !signOut.isHittable {
            swipeUp()
        }
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        signOut.tap()
        let confirm = alerts.buttons["Выйти"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "no «Выйти на этом iPhone?» alert")
        confirm.tap()
    }
}

extension XCUIElement {
    /// Replaces a text field's text.
    func clearAndType(_ text: String) {
        if let old = value as? String, !old.isEmpty {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        typeText(text)
    }
}

extension XCUIElement {
    /// «Кому-нибудь»: what its line says, and whether it can be tapped.
    func expect(_ value: String, enabled: Bool, timeout: TimeInterval = 8, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end, (self.value as? String ?? "") != value || isEnabled != enabled {
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertEqual(self.value as? String ?? "", value, line: line)
        XCTAssertEqual(isEnabled, enabled, line: line)
    }
}
