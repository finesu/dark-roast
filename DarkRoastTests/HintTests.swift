import XCTest
@testable import DarkRoast

final class HintTests: XCTestCase {
    private let noFlags = "With no flags, caffeinate works the same as -i."
    private let battery = "On battery, -s has no effect. It works only on AC power."
    private let offNow = "Turns the display off on Start. The Mac locks if Lock Screen settings require a password."
    private let keepOn = "Keeps the display on. Adds the -d flag."
    private let auto = "The display sleeps on its usual schedule."

    private func settings(_ i: Bool, _ m: Bool, _ s: Bool, _ display: DisplayMode) -> CaffeinateSettings {
        CaffeinateSettings(idleSleep: i, diskSleep: m, systemSleep: s, display: display)
    }

    func testDisplayHintsOnACPower() {
        XCTAssertEqual(settings(true, true, true, .offNow).hint(onBattery: false), offNow)
        XCTAssertEqual(settings(true, true, true, .keepOn).hint(onBattery: false), keepOn)
        XCTAssertEqual(settings(true, true, true, .auto).hint(onBattery: false), auto)
    }

    func testBatteryHintWinsOverEveryDisplayHint() {
        for display in DisplayMode.allCases {
            XCTAssertEqual(settings(true, true, true, display).hint(onBattery: true), battery)
            XCTAssertEqual(settings(false, false, true, display).hint(onBattery: true), battery)
        }
    }

    func testBatteryWithoutSystemSleepShowsTheDisplayHint() {
        XCTAssertEqual(settings(true, true, false, .offNow).hint(onBattery: true), offNow)
        XCTAssertEqual(settings(true, true, false, .keepOn).hint(onBattery: true), keepOn)
        XCTAssertEqual(settings(true, true, false, .auto).hint(onBattery: true), auto)
    }

    func testNoFlagsHintWinsOverOffNowAndAuto() {
        for onBattery in [false, true] {
            XCTAssertEqual(settings(false, false, false, .offNow).hint(onBattery: onBattery), noFlags)
            XCTAssertEqual(settings(false, false, false, .auto).hint(onBattery: onBattery), noFlags)
        }
    }

    /// Keep on adds `-d`, so there is a flag even with all three tiles off.
    func testKeepOnWithoutTilesIsNotNoFlags() {
        XCTAssertEqual(settings(false, false, false, .keepOn).hint(onBattery: false), keepOn)
        XCTAssertEqual(settings(false, false, false, .keepOn).hint(onBattery: true), keepOn)
    }

    func testAnySingleTileIsAFlag() {
        XCTAssertEqual(settings(true, false, false, .auto).hint(onBattery: false), auto)
        XCTAssertEqual(settings(false, true, false, .auto).hint(onBattery: false), auto)
        XCTAssertEqual(settings(false, false, true, .auto).hint(onBattery: false), auto)
    }
}
