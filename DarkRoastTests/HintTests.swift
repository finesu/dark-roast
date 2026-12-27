import XCTest
@testable import DarkRoast

final class HintTests: XCTestCase {
    private let noFlags = "With no flags, caffeinate works the same as -i."
    private let battery = "On battery, -s has no effect. It needs AC power."
    private let offNow = "Display turns off on Start and may lock your Mac."
    private let keepOn = "Keeps the display on. Adds the -d flag."
    private let auto = "The display sleeps on its usual schedule."

    private func settings(_ i: Bool, _ m: Bool, _ s: Bool, _ display: DisplayMode) -> CaffeinateSettings {
        CaffeinateSettings(idleSleep: i, diskSleep: m, systemSleep: s, display: display)
    }

    func testDisplayHintsOnACPower() {
        XCTAssertEqual(settings(true, true, true, .offNow).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), offNow)
        XCTAssertEqual(settings(true, true, true, .keepOn).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), keepOn)
        XCTAssertEqual(settings(true, true, true, .auto).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), auto)
    }

    func testBatteryHintWinsOverEveryDisplayHint() {
        for display in DisplayMode.allCases {
            XCTAssertEqual(settings(true, true, true, display).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), battery)
            XCTAssertEqual(settings(false, false, true, display).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), battery)
        }
    }

    func testBatteryWithoutSystemSleepShowsTheDisplayHint() {
        XCTAssertEqual(settings(true, true, false, .offNow).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), offNow)
        XCTAssertEqual(settings(true, true, false, .keepOn).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), keepOn)
        XCTAssertEqual(settings(true, true, false, .auto).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), auto)
    }

    func testNoFlagsHintWinsOverOffNowAndAuto() {
        for onBattery in [false, true] {
            XCTAssertEqual(settings(false, false, false, .offNow).hint(onBattery: onBattery, isRunning: false, needsRestart: false, isTypingHours: false), noFlags)
            XCTAssertEqual(settings(false, false, false, .auto).hint(onBattery: onBattery, isRunning: false, needsRestart: false, isTypingHours: false), noFlags)
        }
    }

    /// Keep on adds `-d`, so there is a flag even with all three tiles off.
    func testKeepOnWithoutTilesIsNotNoFlags() {
        XCTAssertEqual(settings(false, false, false, .keepOn).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), keepOn)
        XCTAssertEqual(settings(false, false, false, .keepOn).hint(onBattery: true, isRunning: false, needsRestart: false, isTypingHours: false), keepOn)
    }

    func testAnySingleTileIsAFlag() {
        XCTAssertEqual(settings(true, false, false, .auto).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), auto)
        XCTAssertEqual(settings(false, true, false, .auto).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), auto)
        XCTAssertEqual(settings(false, false, true, .auto).hint(onBattery: false, isRunning: false, needsRestart: false, isTypingHours: false), auto)
    }

    /// Only Off now talks about the moment of Start, so only it reads differently afterwards.
    func testRunningChangesOnlyTheOffNowHint() {
        let hints = DisplayMode.allCases.map {
            settings(true, true, true, $0).hint(onBattery: false, isRunning: true, needsRestart: false, isTypingHours: false)
        }
        XCTAssertEqual(hints, ["The display can sleep, your Mac stays awake.", keepOn, auto])
    }

    func testTypingHintWinsOverEverythingButRestart() {
        for (tiles, onBattery) in [(false, false), (true, true), (true, false)] {
            XCTAssertEqual(
                settings(tiles, tiles, tiles, .offNow).hint(
                    onBattery: onBattery, isRunning: false, needsRestart: false, isTypingHours: true),
                "Type 1 to 99 hours. Then your Mac can sleep again.")
        }
    }

    func testRestartHintWinsOverEverything() {
        for (tiles, onBattery) in [(false, false), (true, true)] {
            XCTAssertEqual(
                settings(tiles, tiles, tiles, .offNow).hint(onBattery: onBattery, isRunning: true, needsRestart: true, isTypingHours: onBattery),
                "Settings changed. Restart to apply them.")
        }
    }
}
