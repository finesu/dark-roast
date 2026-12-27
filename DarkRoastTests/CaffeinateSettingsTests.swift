import XCTest
@testable import DarkRoast

final class CaffeinateSettingsTests: XCTestCase {
    // The expected values are written out by hand, so a mistake in the code can't repeat itself here.

    /// `plain` is expected in Off now and Auto, `keepOn` in Keep on.
    private let flagTable: [(i: Bool, m: Bool, s: Bool, plain: String?, keepOn: String)] = [
        (false, false, false, nil,    "-d"),
        (true,  false, false, "-i",   "-di"),
        (false, true,  false, "-m",   "-dm"),
        (false, false, true,  "-s",   "-ds"),
        (true,  true,  false, "-im",  "-dim"),
        (true,  false, true,  "-is",  "-dis"),
        (false, true,  true,  "-ms",  "-dms"),
        (true,  true,  true,  "-ims", "-dims"),
    ]

    private let limitTable: [(limit: TimeLimit, arguments: [String], text: String)] = [
        (.none,      [],              ""),
        (.oneHour,   ["-t", "3600"],  " -t 3600"),
        (.fiveHours, ["-t", "18000"], " -t 18000"),
        (.custom(Hours(typed: "99")!), ["-t", "356400"], " -t 356400"),
    ]

    private let displayTable: [(mode: DisplayMode, ending: String)] = [
        (.offNow, " & pmset displaysleepnow"),
        (.keepOn, " &"),
        (.auto,   " &"),
    ]

    func testAll96Combinations() {
        var checked = 0
        for row in flagTable {
            for display in displayTable {
                for limit in limitTable {
                    let settings = CaffeinateSettings(
                        idleSleep: row.i, diskSleep: row.m, systemSleep: row.s,
                        display: display.mode, limit: limit.limit)
                    let flags = display.mode == .keepOn ? row.keepOn : row.plain

                    XCTAssertEqual(
                        settings.arguments, (flags.map { [$0] } ?? []) + limit.arguments, "\(settings)")
                    XCTAssertEqual(
                        settings.shellLine,
                        "caffeinate" + (flags.map { " " + $0 } ?? "") + limit.text + display.ending,
                        "\(settings)")
                    checked += 1
                }
            }
        }
        XCTAssertEqual(checked, 96)
    }

    /// Fails when a new case is added without a row in the tables above.
    func testTablesCoverEveryChoice() {
        XCTAssertEqual(displayTable.map(\.mode), DisplayMode.allCases)
        XCTAssertEqual(Set(flagTable.map { [$0.i, $0.m, $0.s] }).count, 8)
    }

    func testTypedHours() {
        let table: [(text: String, count: Int?)] = [
            ("", nil), ("0", nil), ("00", nil), ("abc", nil), ("1", 1), ("05", 5), ("007", 7), ("99", 99), ("100", 10),
            ("0100", 10), ("12 hours", 12), ("-3", 3), ("1\n2", 12), ("١٢", nil), ("１２", nil), ("²", nil),
        ]
        for row in table { XCTAssertEqual(Hours(typed: row.text)?.count, row.count, row.text) }
        for count in 1...99 {
            XCTAssertEqual(Hours(typed: String(count)).map { TimeLimit.custom($0).seconds }, count * 3600)
        }
    }

    /// `-w` comes last, and never by itself: the user's choices don't include it.
    func testWatchedPID() {
        var settings = CaffeinateSettings(limit: .fiveHours)
        XCTAssertFalse(settings.arguments.contains("-w"))
        settings.watchedPID = 123
        XCTAssertEqual(settings.arguments, ["-ims", "-t", "18000", "-w", "123"])
        XCTAssertEqual(settings.shellLine, "caffeinate -ims -t 18000 -w 123 & pmset displaysleepnow")
        settings = CaffeinateSettings(idleSleep: false, diskSleep: false, systemSleep: false, watchedPID: 123)
        XCTAssertEqual(settings.arguments, ["-w", "123"])
    }

    // Whole lines, exactly as the user sees them.
    func testCompleteLines() {
        XCTAssertEqual(CaffeinateSettings().shellLine, "caffeinate -ims & pmset displaysleepnow")
        XCTAssertEqual(CaffeinateSettings(display: .keepOn).shellLine, "caffeinate -dims &")
        XCTAssertEqual(
            CaffeinateSettings(diskSleep: false, systemSleep: false, display: .auto, limit: .fiveHours).shellLine,
            "caffeinate -i -t 18000 &")
        XCTAssertEqual(
            CaffeinateSettings(idleSleep: false, diskSleep: false, systemSleep: false, display: .auto).shellLine,
            "caffeinate &")
    }
}
