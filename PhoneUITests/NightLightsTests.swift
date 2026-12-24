import XCTest

/// What a night light comes back with, kept on this iPhone.
/// Plain logic: no app is launched.
final class NightLightsTests: XCTestCase {
    private let suite = "me.lovearound.night-lights-tests"
    private var defaults: UserDefaults!
    private let honey = JSONValue.object(["color": .string("#E5A93B"), "brightness": .int(20)])

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testEachLightHasItsOwnAndARestartKeepsIt() {
        NightLights(defaults: defaults).remember("d1", "ring", honey)
        XCTAssertEqual(NightLights(defaults: defaults).last("d1", "ring"), honey)
        XCTAssertNil(NightLights(defaults: defaults).last("d1", "strip"))
        XCTAssertNil(NightLights(defaults: defaults).last("d2", "ring"))
    }

    func testARemovedDeviceAndASignOutForgetIt() {
        let lights = NightLights(defaults: defaults)
        lights.remember("d1", "ring", honey)
        lights.remember("d10", "ring", honey)
        lights.loaded(["d10"])
        XCTAssertNil(lights.last("d1", "ring"))
        XCTAssertEqual(lights.last("d10", "ring"), honey)
        lights.clear()
        XCTAssertNil(lights.last("d10", "ring"))
    }

    func testWhatCannotBeReadIsNothing() {
        defaults.set(Data("{oops".utf8), forKey: "nightLights")
        XCTAssertNil(NightLights(defaults: defaults).last("d1", "ring"))
    }
}
