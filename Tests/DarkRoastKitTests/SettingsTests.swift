import XCTest
@testable import DarkRoastKit

final class SettingsTests: XCTestCase {
    func testDefaultIsTheOriginalCommand() {
        XCTAssertEqual(CaffeinateSettings().fullCommand, "caffeinate -ims & pmset displaysleepnow")
    }

    func testKeepOnAddsDAndNeverSleepsTheDisplay() {
        let settings = CaffeinateSettings(display: .keepOn)
        XCTAssertEqual(settings.fullCommand, "caffeinate -dims &")
    }

    func testTimeLimitIsInSeconds() {
        let settings = CaffeinateSettings(diskSleep: false, systemSleep: false, display: .auto, hours: 4)
        XCTAssertEqual(settings.arguments, ["-i", "-t", "14400"])
    }

    func testNoFlags() {
        let settings = CaffeinateSettings(idleSleep: false, diskSleep: false, systemSleep: false, display: .auto)
        XCTAssertTrue(settings.hasNoFlags)
        XCTAssertEqual(settings.fullCommand, "caffeinate &")
    }

    func testProcessListKeepsOnlyRealCaffeinate() {
        let found = parseCaffeinateProcesses("""
          501 /usr/bin/caffeinate -i -t 300
          502 caffeinate
          503 grep caffeinate
          504 /bin/sh -c caffeinate -i
          505 (caffeinate)
        """)
        XCTAssertEqual(found, [
            CaffeinateProcess(pid: 501, command: "caffeinate -i -t 300"),
            CaffeinateProcess(pid: 502, command: "caffeinate"),
        ])
    }

    func testClock() {
        XCTAssertEqual(clock(65), "01:05")
        XCTAssertEqual(clock(3661), "1:01:01")
    }
}
