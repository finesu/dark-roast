import AppKit
import XCTest
@testable import DarkRoast

/// Runs real processes. `caffeinate` is the real one unless a test says otherwise.
/// `pmset` is always a stand-in that writes its arguments to a file, so the display never turns off.
@MainActor
final class BrewTests: XCTestCase {
    private var folder: URL!
    private var brews: [Brew] = []
    /// The tests run inside the app, so its PID is the one `caffeinate` watches.
    private let watch = " -w \(ProcessInfo.processInfo.processIdentifier)"

    private static let caffeinate = URL(filePath: "/usr/bin/caffeinate")
    private static let missing = URL(filePath: "/nonexistent/program")
    /// These two exit right away, with 0 and with 1, whatever the arguments are.
    private static let succeeds = URL(filePath: "/usr/bin/true")
    private static let fails = URL(filePath: "/usr/bin/false")

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Leaves no process behind, also after a failed test.
    override func tearDown() async throws {
        brews.forEach { $0.stopBeforeQuit() }
        try FileManager.default.removeItem(at: folder)
    }

    // MARK: Start

    func testStartRunsTheChosenFlagsAndTheirAssertions() async throws {
        let brew = try makeBrew()
        brew.settings.display = .keepOn
        brew.start()

        let pid = try XCTUnwrap(brew.run?.pid)
        XCTAssertEqual(texts(brew), ["$ caffeinate -dims\(watch) &", "[1] \(pid)"])
        XCTAssertEqual(try output("/bin/ps", "-o", "args=", "-p", "\(pid)"), "/usr/bin/caffeinate -dims\(watch)")
        let names = ["PreventUserIdleDisplaySleep", "PreventUserIdleSystemSleep", "PreventDiskIdle", "PreventSystemSleep"]
        await wait("all assertions") {
            let held = self.assertions(of: pid)
            return names.allSatisfy(held.contains)
        }
        XCTAssertEqual(brew.nextCommand, "")
    }

    func testSecondStartDoesNothing() throws {
        let brew = try makeBrew()
        brew.start()
        let pid = brew.run?.pid
        brew.start()
        XCTAssertEqual(brew.run?.pid, pid)
        XCTAssertEqual(brew.log.count, 2)
    }

    func testOffNowRunsPmsetOnce() async throws {
        let brew = try makeBrew()
        brew.start()
        await wait("pmset") { self.pmsetCalls() != "" }
        XCTAssertEqual(pmsetCalls(), "displaysleepnow\n")
    }

    func testKeepOnAndAutoNeverRunPmset() async throws {
        let brew = try makeBrew()
        for display in [DisplayMode.keepOn, .auto] {
            brew.settings.display = display
            brew.start()
            brew.stop()
            await wait("stopped") { !brew.isRunning }
        }
        // Long enough for the stand-in to have written its line, had it been started.
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(pmsetCalls(), "")
    }

    func testFailedLaunchStaysStoppedAndLeavesTheDisplayOn() async throws {
        let brew = try makeBrew(caffeinate: Self.missing)
        brew.start()
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(brew.log.count, 2)
        XCTAssertTrue(brew.log[1].text.hasPrefix("caffeinate: "), brew.log[1].text)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(pmsetCalls(), "")
    }

    func testPmsetFailureKeepsCaffeinateRunning() async throws {
        let failing = try makeBrew(pmset: Self.fails)
        failing.start()
        await wait("message") { self.texts(failing).last == "pmset: failed with exit code 1" }
        XCTAssertTrue(isAlive(try XCTUnwrap(failing.run?.pid)))

        let absent = try makeBrew(pmset: Self.missing)
        absent.start()
        XCTAssertTrue(try XCTUnwrap(absent.log.last).text.hasPrefix("pmset: "))
        XCTAssertTrue(isAlive(try XCTUnwrap(absent.run?.pid)))
    }

    // MARK: Stop and exit

    func testStopEndsOnlyOurProcess() async throws {
        let stranger = try startStranger()
        defer { stranger.terminate() }
        let brew = try makeBrew()
        brew.start()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.stop()
        await wait("stopped") { !brew.isRunning }

        XCTAssertFalse(isAlive(pid))
        XCTAssertEqual(assertions(of: pid), "")
        XCTAssertTrue(stranger.isRunning)
        XCTAssertEqual(texts(brew).suffix(2), ["$ kill \(pid)", "[1]  + terminated caffeinate -ims\(watch)"])
        XCTAssertEqual(brew.nextCommand, "caffeinate -ims\(watch) & pmset displaysleepnow")
    }

    func testStopWhenStoppedDoesNothing() throws {
        let brew = try makeBrew()
        brew.stop()
        brew.restart()
        brew.stopBeforeQuit()
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(brew.log, [])
    }

    /// The process is gone, but the app hasn't heard of it yet: the main thread is busy with the click.
    func testStopJustAsTheProcessEnds() async throws {
        let brew = try makeBrew(caffeinate: Self.succeeds)
        brew.start()
        let pid = try XCTUnwrap(brew.run?.pid)
        usleep(300_000)
        XCTAssertFalse(isAlive(pid))
        XCTAssertTrue(brew.isRunning)
        brew.stop()
        await wait("stopped") { !brew.isRunning }
        XCTAssertEqual(texts(brew).last, "[1]  + done       caffeinate -ims\(watch)")
    }

    /// `caffeinate -t` exits with 0 when the time is over. The shortest limit is an hour, so a stand-in does it.
    func testTimeLimitOver() async throws {
        let brew = try makeBrew(caffeinate: Self.succeeds)
        brew.settings.limit = .oneHour
        brew.start()
        await wait("stopped") { !brew.isRunning }
        XCTAssertEqual(texts(brew).last, "[1]  + done       caffeinate -ims -t 3600\(watch)")
    }

    func testKilledFromOutside() async throws {
        for (signal, word) in [(SIGTERM, "terminated"), (SIGKILL, "killed    "), (SIGINT, "signal 2")] {
            let brew = try makeBrew()
            brew.start()
            kill(try XCTUnwrap(brew.run?.pid), signal)
            await wait("stopped") { !brew.isRunning }
            XCTAssertEqual(texts(brew).last, "[1]  + \(word) caffeinate -ims\(watch)")
        }
    }

    func testExitWithAnError() async throws {
        let brew = try makeBrew(caffeinate: Self.fails)
        brew.start()
        await wait("stopped") { !brew.isRunning }
        XCTAssertEqual(texts(brew).last, "[1]  + exit 1 caffeinate -ims\(watch)")
    }

    // MARK: Changes while running

    func testChangedFlagsNeedARestartUntilTheyAreChangedBack() throws {
        let brew = try makeBrew()
        brew.start()
        let pid = brew.run?.pid
        XCTAssertFalse(brew.needsRestart)

        brew.settings.diskSleep = false
        XCTAssertTrue(brew.needsRestart)
        XCTAssertEqual(brew.nextCommand, "caffeinate -is\(watch) & pmset displaysleepnow")
        XCTAssertEqual(brew.run?.pid, pid)

        brew.settings.diskSleep = true
        XCTAssertFalse(brew.needsRestart)
        brew.settings.limit = .fiveHours
        XCTAssertTrue(brew.needsRestart)
    }

    func testTypedHoursWhileRunning() throws {
        let brew = try makeBrew()
        brew.settings.limit = .fiveHours
        brew.start()
        brew.typeHours(Hours(typed: "7"))
        XCTAssertTrue(brew.needsRestart)
        XCTAssertEqual(brew.nextCommand, "caffeinate -ims -t 25200\(watch) & pmset displaysleepnow")
        // The same command as the preset that runs.
        brew.typeHours(Hours(typed: "5"))
        XCTAssertFalse(brew.needsRestart)
        brew.typeHours(Hours(typed: "7"))
        brew.restart()
        let run = try XCTUnwrap(brew.run)
        XCTAssertEqual(run.summary(at: run.started.advanced(by: .seconds(65))), "01:05 of 7:00:00 · PID \(run.pid)")
    }

    func testEmptyHoursGoBackToTheLastPreset() throws {
        let brew = try makeBrew()
        brew.typeHours(Hours(typed: "7"))
        brew.typeHours(nil)
        XCTAssertEqual(brew.settings.limit, .none)

        brew.settings.limit = .oneHour
        brew.settings.limit = .fiveHours
        brew.typeHours(Hours(typed: "7"))
        brew.settings.diskSleep = false
        brew.typeHours(nil)
        XCTAssertEqual(brew.settings.limit, .fiveHours)
        XCTAssertNil(brew.typedHours)
    }

    func testPresetKeepsTheTypedHours() throws {
        let brew = try makeBrew()
        brew.typeHours(Hours(typed: "7"))
        brew.settings.limit = .oneHour
        XCTAssertEqual(brew.typedHours?.count, 7)
        XCTAssertEqual(brew.settings.arguments, ["-ims", "-t", "3600"])
    }

    func testSwappingOffNowAndAutoNeedsNoRestart() throws {
        let brew = try makeBrew()
        brew.start()
        brew.settings.display = .auto
        XCTAssertFalse(brew.needsRestart)
        brew.settings.display = .keepOn
        XCTAssertTrue(brew.needsRestart)
    }

    func testRestartReplacesTheProcessAndIgnoresTheOldExit() async throws {
        let brew = try makeBrew()
        brew.start()
        let old = try XCTUnwrap(brew.run?.pid)
        brew.settings.display = .keepOn
        brew.restart()
        let new = try XCTUnwrap(brew.run?.pid)

        XCTAssertNotEqual(old, new)
        XCTAssertEqual(texts(brew).suffix(3), ["$ kill \(old)", "$ caffeinate -dims\(watch) &", "[1] \(new)"])
        await wait("the old process is gone") { !self.isAlive(old) }
        // Time for its exit to reach the main thread.
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(brew.run?.pid, new)
        XCTAssertTrue(isAlive(new))
        XCTAssertEqual(texts(brew).last, "[1] \(new)")
    }

    func testRestartThatCantLaunchEndsStopped() async throws {
        let program = folder.appending(path: "caffeinate")
        try FileManager.default.createSymbolicLink(at: program, withDestinationURL: Self.caffeinate)
        let brew = try makeBrew(caffeinate: program)
        brew.start()
        let old = try XCTUnwrap(brew.run?.pid)
        try FileManager.default.removeItem(at: program)
        brew.settings.diskSleep = false
        brew.restart()
        XCTAssertFalse(brew.isRunning)
        XCTAssertTrue(try XCTUnwrap(brew.log.last).text.hasPrefix("caffeinate: "))
        await wait("the old process is gone") { !self.isAlive(old) }
    }

    func testDisplayOffLeavesCaffeinateAlone() async throws {
        let brew = try makeBrew()
        brew.settings.display = .auto
        brew.start()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.turnDisplayOff()
        await wait("pmset") { self.pmsetCalls() == "displaysleepnow\n" }
        XCTAssertEqual(brew.run?.pid, pid)
        XCTAssertTrue(isAlive(pid))
        XCTAssertEqual(texts(brew).last, "$ pmset displaysleepnow")
    }

    // MARK: What the window shows

    func testSummary() throws {
        let brew = try makeBrew()
        brew.settings.display = .auto
        brew.start()
        let unlimited = try XCTUnwrap(brew.run)
        // The clock is the point: it stops while the Mac sleeps, as the one of `caffeinate -t` does. `Date` goes on.
        let _: SuspendingClock.Instant = unlimited.started
        XCTAssertEqual(unlimited.summary(at: unlimited.started.advanced(by: .seconds(65))), "01:05 · PID \(unlimited.pid)")
        XCTAssertEqual(unlimited.summary(at: unlimited.started.advanced(by: .seconds(-5))), "00:00 · PID \(unlimited.pid)")
        brew.settings.limit = .fiveHours
        brew.restart()
        let limited = try XCTUnwrap(brew.run)
        XCTAssertEqual(limited.summary(at: limited.started.advanced(by: .seconds(3725))), "1:02:05 of 5:00:00 · PID \(limited.pid)")
    }

    /// `caffeinate` exits some time after the limit.
    func testSummaryNeverShowsMoreThanTheLimit() throws {
        let brew = try makeBrew()
        brew.settings.display = .auto
        brew.settings.limit = .oneHour
        brew.start()
        let limited = try XCTUnwrap(brew.run)
        for (seconds, time) in [(3599, "59:59"), (3600, "1:00:00"), (3601, "1:00:00"), (3660, "1:00:00")] {
            XCTAssertEqual(
                limited.summary(at: limited.started.advanced(by: .seconds(seconds))), "\(time) of 1:00:00 · PID \(limited.pid)")
        }
        brew.settings.limit = .none
        brew.restart()
        let unlimited = try XCTUnwrap(brew.run)
        XCTAssertEqual(
            unlimited.summary(at: unlimited.started.advanced(by: .seconds(360_000))), "100:00:00 · PID \(unlimited.pid)")
    }

    /// After a late wake it goes on from now, and doesn't make up for the missed seconds.
    func testNextSecondOfTheSummary() throws {
        let brew = try makeBrew()
        brew.start()
        let run = try XCTUnwrap(brew.run)
        for (now, next) in [(0, 1000), (1, 1000), (999, 1000), (1000, 2000), (1001, 2000), (88_500, 89_000)] {
            XCTAssertEqual(
                run.nextSecond(after: run.started.advanced(by: .milliseconds(now))),
                run.started.advanced(by: .milliseconds(next)), "\(now) ms")
        }
    }

    func testCopyLeavesOutTheWatchedPID() throws {
        let brew = try makeBrew()
        XCTAssertEqual(brew.nextCommand, "caffeinate -ims\(watch) & pmset displaysleepnow")
        XCTAssertEqual(brew.commandToCopy, "caffeinate -ims & pmset displaysleepnow")
        brew.start()
        XCTAssertEqual(brew.commandToCopy, "caffeinate -ims & pmset displaysleepnow")
    }

    // MARK: Quit and crash

    /// A crash of the app can't be tested from inside it, so a helper dies in its place.
    func testCaffeinateEndsWithTheWatchedProcess() async throws {
        let stranger = try startStranger()
        defer { stranger.terminate() }
        let helper = try Process.run(URL(filePath: "/bin/sleep"), arguments: ["60"])
        defer { helper.terminate() }
        let brew = try makeBrew(watchedPID: helper.processIdentifier)
        // With no flags too, `-w` alone has to keep the Mac awake.
        brew.settings = CaffeinateSettings(idleSleep: false, diskSleep: false, systemSleep: false, display: .auto)
        brew.start()
        let pid = try XCTUnwrap(brew.run?.pid)
        await wait("the assertion") { self.assertions(of: pid).contains("PreventUserIdleSystemSleep") }

        kill(helper.processIdentifier, SIGKILL)
        await wait("stopped") { !brew.isRunning }
        XCTAssertFalse(isAlive(pid))
        XCTAssertTrue(stranger.isRunning)
        XCTAssertEqual(texts(brew).last, "[1]  + done       caffeinate -w \(helper.processIdentifier)")
    }

    /// `-w` must not switch `-t` off. Runs without `Brew`, because its shortest limit is an hour.
    func testTimeLimitWorksTogetherWithTheWatchedProcess() async throws {
        let process = try Process.run(
            Self.caffeinate, arguments: ["-i", "-t", "1", "-w", String(ProcessInfo.processInfo.processIdentifier)])
        defer { process.terminate() }
        await wait("the time limit") { !process.isRunning }
        XCTAssertEqual(process.terminationReason, .exit)
        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testQuitEndsOnlyOurProcess() async throws {
        let stranger = try startStranger()
        defer { stranger.terminate() }
        let brew = try makeBrew()
        let delegate = AppDelegate(brew: brew, updates: Updates(engine: EngineStandIn()))
        brew.start()
        let pid = try XCTUnwrap(brew.run?.pid)
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        await wait("gone") { !self.isAlive(pid) }
        XCTAssertTrue(stranger.isRunning)
    }

    func testLogKeepsTheLast40Lines() throws {
        let brew = try makeBrew(caffeinate: Self.missing)
        for _ in 0..<30 { brew.start() }
        XCTAssertEqual(brew.log.count, 40)
        XCTAssertEqual(brew.log.last?.id, 59)
    }

    // MARK: Helpers

    private func makeBrew(caffeinate: URL = caffeinate, pmset: URL? = nil, watchedPID: Int32 = getpid()) throws -> Brew {
        // Kill all has its own tests.
        let brew = Brew(
            caffeinate: caffeinate, pmset: try pmset ?? standInPmset(), listProcesses: { [] },
            terminate: { _ in .gone }, play: { _ in }, watchedPID: watchedPID)
        brews.append(brew)
        return brew
    }

    private var pmsetLog: URL { folder.appending(path: "pmset.log") }

    private func pmsetCalls() -> String {
        (try? String(contentsOf: pmsetLog, encoding: .utf8)) ?? ""
    }

    private func standInPmset() throws -> URL {
        let script = folder.appending(path: "pmset")
        try "#!/bin/sh\necho \"$@\" >> '\(pmsetLog.path)'\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return script
    }

    /// Someone else's caffeinate. The timeout ends it even if the test crashes.
    private func startStranger() throws -> Process {
        try Process.run(Self.caffeinate, arguments: ["-i", "-t", "60"])
    }

    private func texts(_ brew: Brew) -> [String] { brew.log.map(\.text) }

    private func isAlive(_ pid: Int32) -> Bool { kill(pid, 0) == 0 }

    private func assertions(of pid: Int32) -> String {
        let all = (try? output("/usr/bin/pmset", "-g", "assertions")) ?? ""
        return all.split(separator: "\n").filter { $0.contains("pid \(pid)(") }.joined(separator: "\n")
    }

    private func output(_ program: String, _ arguments: String...) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: program)
        process.arguments = arguments
        process.standardOutput = pipe
        try process.run()
        // Read before waiting: a full pipe would block the program forever.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func wait(
        _ what: String, file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool
    ) async {
        for _ in 0..<250 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Waited 5 seconds for: \(what)", file: file, line: line)
    }
}
