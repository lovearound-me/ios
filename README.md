# Love Around for iPhone and Apple Watch

Tap a circle on your phone or your wrist, and someone you're thinking of gets
a bare "someone is thinking of you": no name, no message. When someone thinks
of you, the screen edges glow in your color and hearts, cats and flowers
float up. You never learn who it was.

Status: version 1.0, on its way to the App Store. The iPhone app gets
signals while it is open (the server's WebSocket, as the Mac app) and by
Apple push in the background. watchOS doesn't let ordinary apps keep a
WebSocket open ([TN3135](https://developer.apple.com/documentation/technotes/tn3135-low-level-networking-on-watchos)),
so the watch app gets hearts only as its own push notifications, sent to it
straight from the server: it works without the iPhone app, and with the
iPhone's receiving off.

## The iPhone app

- **Sign in**, all of it in the app: Apple's button; Google's own sign-in
  library (GoogleSignIn: Google's account chooser over the app, its ID token
  traded for a Firebase session; the client is the iPhone app's in Firebase,
  `GIDClientID` in Info.plist); or an email and a password in a form that
  signs in or makes the account, with «Забыли пароль?», as on the site. One
  account per email: an email whose account was made another way is told to
  sign in that way. The app keeps the Firebase refresh token in the Keychain.
- **«Проверь почту»** (`Phone/VerifyView.swift`): an account made here with
  an email and a password gets Firebase's email with a link
  (`accounts:sendOobCode` VERIFY_EMAIL, in the app's language) and this
  screen with «Позже». The server's 403 `email_not_verified` (a check it will
  switch on later) brings it without «Позже»: the book, the socket and push
  wait for the link. `AppModel.appRequiresVerify` (off) would do that for
  every unconfirmed email account at start and sign-in, without the server.
  «Я подтвердил(а)» (and coming back to the app) looks the account up and
  takes a fresh ID token, which then carries `email_verified`.
- **Notifications** are asked for once after signing in, after a screen of
  ours that says what they are for; «Не сейчас» leaves it to Settings.
- **«Сердечки»** (variant Б of the mockups): a big heart for «Кому-нибудь на
  свете» (once an hour), the close people in circles three to a row, then
  «Вся книга». A tap sends. «Кому-нибудь» says «улетело» only once the
  server took it, and its hour (`Phone/AnyoneWait.swift`) also follows the
  socket's `limits`: one sent from another device dims the circle here at
  once.
- **Widgets** (`Widgets/`, target LoveAroundWidgets): on the home screen
  «Один человек» (small, the person picked in the widget's settings) and
  «Близкие» (medium: four in a row, «›» for the next four close people;
  large: honeycomb with «Кому-нибудь»).
  A bubble sends a heart without opening the app (App Intents,
  `WidgetShared/Intents.swift`). Nothing is counted. iOS 18: Control Center
  buttons «♥ <person>» and «✨ Кому-нибудь», also for the lock screen's
  buttons and the Action button. Siri: «Love Around, сердечко Маме», "Love Around, send a heart to Mom"
  (`Phone/Shortcuts.swift`). They sign in with the app's session, which
  lives in the app group's part of the Keychain.
- **«Книга»**: «Рядом» in its order (drag to change it), the others; a
  person's card: name, color, «Рядом», their Love ID, removing. «+» adds by
  a Love ID link, also from `lovearound://add/<code>`.
- **«Устройства»**: the account's devices, by the server's device protocol v1
  ([lovearound.me/docs/devices](https://lovearound.me/docs/devices)). The
  tab reads "Devices" in every language but Russian.
  - «Подключить устройство», three ways: nearby over Bluetooth; the six
    digits on its screen (a watch, a lamp); a token for a board of one's own.
  - **A board with Wi-Fi, over Bluetooth** (`ConnectViews.swift`,
    `BoardLink.swift`): Espressif's provisioning
    ([ESPProvision](https://github.com/espressif/esp-idf-provisioning-ios),
    BLE, Security 2 with one public username and password for every board
    until boards have codes of their own (`BoardKey`), names that begin
    `LoveAround-`). The
    app reads the board's `about` (`lovearound-about`), the person confirms
    what it is and wants, picks a network from the board's own scan, and
    only once the board has joined it is the device made on the server and
    its token sent (`lovearound-token`). A board that never comes online is
    removed again. The password goes to the board, never to the server.
  - **A toy without Wi-Fi** (`link: "phone"`, `ToyCenter.swift`): the phone
    is its link. One CoreBluetooth central (service `80e80001-…`, JSON
    messages in chunks with a flag byte) over a bonded, encrypted link; the
    toy's `about` goes to the server, its settings come from there and are
    written to the toy when it is near. A heart shown on this phone is
    written to the toy; a press of its button is a heart from the account.
    With the app closed the toy reads the heart's notification itself
    (ANCS): the app only says so before iOS asks.
  - **A device's card** is built from what the device said about itself
    (`DeviceParts.swift`, `PartViews.swift`): a row and a page per part
    (light, sound, vibration, motion, switch, screen, button; a kind the
    app does not know is left out), «Пробное сердечко», who it can show and send
    to, «Настроить заново». A change is sent after a pause and shows
    «Передаём устройству…» until the device says it applied it. A device
    that said nothing keeps the plain card.
  - `--demo` has a made-up board and a made-up toy, so all of this can be
    walked without hardware (the board's Wi-Fi password is `12345678`).
- **«Настройки»**: my color, hearts from anyone, pause, my Love ID, how the
  account signs in, sign out, delete the account (an account that signs in
  with Apple confirms with Apple once more, and Apple forgets the app too:
  `AppleSignIn.revoke`), help and privacy pages. The site's pages open over
  the app (`SFSafariViewController`), not in Safari.

## The watch app

## What it does

- **Sign in** with «Войти через Apple», or «Войти по коду»: the watch shows a QR
  code and six digits; the iPhone camera opens
  `lovearound.me/login/devices#<code>`, or the digits go in by hand on a
  computer. Whoever confirms the code there gets the watch on their account.
  The code lives 10 minutes and works once (API: `POST /v1/pairing`).
- Apple with an email that already has an account (made with Google or a
  password) can't sign in on the watch: it offers the code instead.
- Either way the watch ends up with a **device token**, kept in the Keychain.
  It shows among the account's devices, and removing it there signs the
  watch out; «Выйти» on the watch removes it from there too
  (`DELETE /v1/devices/self`). The watch never holds the account's own
  sign-in.
- **The main screen**, as Settings → «Вид» says: «Соты» (the default,
  bubbles packed like the watch's own app screen, smaller towards the
  edges), «Кружочки» (like the Mac menu), «Кружочки с именами», «Список».
  «Кому-нибудь на свете» first, then the close people, then everyone else.
  A tap sends; a held finger shows the whole name, letting go sends, sliding
  away cancels.
- **Widgets** (`WatchWidgets/`): on the watch face a ♥ in my color, round
  or in a corner, that opens the app; in the Smart Stack four close people, a tap
  opens the app; watchOS 26: Control Center and Action button buttons that
  send with the watch's device token.
- **«Вибрация»**: a switch, on by default, on the watch and in the
  iPhone's «Уведомление»: the ordinary buzz of a notification, or none.
  Off: the watch registers with `silent` and the server sends it passive
  notifications without sound; the iPhone's extension drops the sound.
- **A heart for me** comes as the watch's own notification
  (`PUT /v1/devices/self/push`), on the watch's terms: its «Получать
  сердечки» (the same switch as «Принимает» in its card on the phone), its
  quiet hours and «кто-нибудь на свете» from that card. The phone's switch,
  pause and quiet hours don't touch it. The notification's long look glows in
  my color (`WKNotificationScene`, category `signal`); with the app in front,
  the whole screen glows and emoji float up. Where the iPhone takes the heart
  too, the wrist shows it once: both carry the same `apns-collapse-id`.
- **Settings**: «Получать сердечки», «Как светится» (my color, and «Показать»
  to try it), the account, sign out, delete the account (App Store rule;
  confirmed with a fresh Apple sign-in, which also lets Apple forget the app).

API docs: [lovearound.me/docs](https://lovearound.me/docs).

## Layout

| Folder | What |
|---|---|
| `Shared/` | For both apps: contacts, Keychain, Apple sign-in through Firebase's REST API (no Firebase SDK), palette, strings, the app mark |
| `Phone/` | The iPhone app (SwiftUI, iOS 17+): Firebase sign-in (Apple, Google, email), the API and WebSocket clients ported from the Mac app, devices over Bluetooth, `Demo.swift` for screenshots |
| `Watch/` | The watch app (SwiftUI, watchOS 10+), its device-token API client, `Demo.swift` |
| `PhoneUITests/`, `WatchUITests/` | UI tests: on made-up data (CI) and against the server (on a Mac) |
| `i18n/` | One dictionary per language, keyed by the Russian text, for both apps |
| `*/Assets.xcassets` | The icon, drawn by `scripts/make-icon.py` (the Mac and Linux icon's gradient and heart, full-bleed: watchOS cuts it to a circle, iOS rounds it) |
| `project.yml` | [XcodeGen](https://github.com/yonaskolb/XcodeGen) spec: the `.xcodeproj` is generated, not kept |

Bundle ids: the iPhone app `me.lovearound.ios`, the watch app
`me.lovearound.ios.watchkitapp`, which travels inside it (one App Store
record) and also runs without an iPhone app installed. The QR
code comes from [swift-qrcode-generator](https://github.com/fwcd/swift-qrcode-generator)
(watchOS has no Core Image QR filter).

## Build

On a Mac with Xcode 16+:

    brew install xcodegen
    xcodegen generate
    open LoveAround.xcodeproj

Before a push, run every test on made-up data on the Mac:

    scripts/test.sh

It builds once and runs the tests side by side on simulators of its own
(`PHONES=2` for fewer at once). `AnyoneWaitTests` there checks the rules of
«Кому-нибудь»'s hour without the app; `HiddenLostTests`, which «Нет связи с …»
hints put away by hand stay away.

GitHub Actions (`.github/workflows/build.yml`) does the same on a clean machine,
only when started by hand: `gh workflow run build`, with `-f screenshots=true`
also a screenshot of every screen in Russian and English (artifact `screenshots`).

Locally, the iPhone app (the scheme `LoveAround` builds the watch app inside
it; `LoveAroundWatch` builds the watch app alone):

    xcodebuild -project LoveAround.xcodeproj -scheme LoveAround \
      -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath build CODE_SIGN_IDENTITY=- build
    scripts/screenshots.sh build/Build/Products/Debug-iphonesimulator/LoveAround.app shots/phone
    scripts/screenshots.sh build/Build/Products/Debug-watchsimulator/LoveAround.app shots/watch

Never test a build made with `CODE_SIGNING_ALLOWED=NO`: unsigned, the watch
widgets have no bundle identifier, and watchOS 27 stops them.

Always build into `build`, one folder per workspace, and reuse it: a new
`-derivedDataPath` for each round takes up to 3 GB and starts cold. Compiled code
is also shared between workspaces through `~/Library/Caches/LoveAround/CompilationCache`
(set in `project.yml`). It has no size limit; delete it when it grows too big, and
the next build fills it again.

UI tests tap through the apps in a simulator. `PhoneDemoUITests` and
`DemoUITests` (made-up data) run in `scripts/test.sh` and CI. On a Mac only, against the real
server (see the files for how): `PhoneLiveUITests` opens the test account
with a one-hour ID token, sends one heart and signs out; `LiveUITests` signs
the watch in by code, sends one heart and signs out.

    xcodebuild test -project LoveAround.xcodeproj -scheme LoveAround \
      -destination 'platform=iOS Simulator,name=<an iPhone>' \
      -only-testing:LoveAroundUITests/PhoneDemoUITests
    xcodebuild test -project LoveAround.xcodeproj -scheme LoveAroundWatch \
      -destination 'platform=watchOS Simulator,name=<a watch>' \
      -only-testing:LoveAroundWatchUITests/DemoUITests

`--demo <name>` draws one screen from made-up data, without signing in. On
the iPhone: `signin notifyIntro home sent anyone anyoneSending anyoneWait empty signal paused book
contact add toys board pair settings`; on the watch: `signin exists code
expired computer connected hive circles named list peek sent anyone empty signal notification
settings layout glow delete`.
Made-up people have Russian names in Russian and English ones elsewhere.

## Translations

The site's 14 languages. The key is the Russian text in the code,
`tr("Книга")`, so there is no `ru.json`; `{site}`-style placeholders are
kept as is. Texts shared with the Mac and web apps are taken from their
dictionaries, so the same thing reads the same everywhere: «Кому-нибудь на
свете» = "Someone out there", informal "you".

    python3 scripts/check-i18n.py   # missing, unused and broken entries

## Privacy

A signal carries no sender. The apps send only what the API needs. The
iPhone keeps the account's Firebase refresh token in its Keychain, and my
color, the pause, when it last sent to whom, whose «Нет связи с …» hints were
put away, which Bluetooth toys are its own and the name (not the password)
of the Wi-Fi it gave a board in `UserDefaults`; a board's Wi-Fi password
goes from the phone to the board over Bluetooth, encrypted, and nowhere
else; the watch keeps its device token and the account's email, and my
color. The server keeps Apple's push token of each (hashed as the key, the
token itself to send). Nothing else. Each bundle says so in its
`PrivacyInfo.xcprivacy`.
See [lovearound.me/privacy](https://lovearound.me/privacy).

## License

MIT
