import XCTest
@testable import DarkRoast

/// Never runs the real `killall`: it would end every `caffeinate` on this Mac. The stand-in writes down its arguments
/// and signals only the PIDs a test gave it. The list is the real one, cut down to processes the test started.
@MainActor
final class KillAllTests: XCTestCase {
    private var folder: URL!
    private var brew: Brew!
    /// Processes that play other apps' `caffeinate`. Really they are children of this app, so their parent is changed in the list.
    private var strangers: [Process] = []
    /// Added to the list as they are: processes that a test can't start for real.
    private var madeUp: [CaffeinateProcess] = []
    private var listError: Error?

    private struct NoList: LocalizedError { var errorDescription: String? { "No list." } }

    private static let nothingFound = "No matching processes belonging to you were found"

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        brew = makeBrew()
        brew.settings.display = .auto
    }

    override func tearDown() async throws {
        brew.stopBeforeQuit()
        // SIGKILL, because one of them ignores SIGTERM.
        for process in strangers where process.isRunning { kill(process.processIdentifier, SIGKILL) }
        try FileManager.default.removeItem(at: folder)
    }

    // MARK: Who is running

    func testNothingRunning() async throws {
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ killall caffeinate", Self.nothingFound])
        XCTAssertEqual(killallCalls(), "caffeinate\n")
    }

    /// Looks the same as Stop, and nothing says that something went wrong.
    func testOnlyOurs() async throws {
        let line = try startOurs()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertTrue(brew.isRunning, "It is running until it is really gone")
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(texts.suffix(2), ["$ killall caffeinate", "[1]  + terminated \(line)"])
    }

    func testOnlyOneOfAnotherApp() async throws {
        let stranger = try startStranger()
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.map(\.pid), [stranger.processIdentifier])
        XCTAssertEqual(texts, [])
        XCTAssertEqual(killallCalls(), "")

        brew.confirmKillAll()
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ killall caffeinate", "1 process stopped"])
        XCTAssertFalse(stranger.isRunning)
    }

    func testCancelEndsNothing() async throws {
        let stranger = try startStranger()
        try startOurs()
        let before = texts
        brew.killAll()
        brew.cancelKillAll()
        XCTAssertNil(brew.killAllWarning)
        try await settle()
        XCTAssertEqual(killallCalls(), "")
        XCTAssertEqual(texts, before)
        XCTAssertTrue(stranger.isRunning)
        XCTAssertTrue(brew.isRunning)
        // Without a card there is nothing to confirm.
        brew.confirmKillAll()
        XCTAssertEqual(texts, before)
    }

    func testOursAndAnother() async throws {
        let stranger = try startStranger()
        let line = try startOurs()
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.map(\.pid), [stranger.processIdentifier], "Ours is not in the warning")
        brew.confirmKillAll()
        await waitForLines(5)
        XCTAssertEqual(texts.suffix(3), ["$ killall caffeinate", "[1]  + terminated \(line)", "1 other process stopped"])
        XCTAssertFalse(brew.isRunning)
        XCTAssertFalse(stranger.isRunning)
    }

    func testSeveralOthers() async throws {
        for _ in 0..<3 { try startStranger() }
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.count, 3)
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ killall caffeinate", "3 processes stopped"])
    }

    // MARK: Changes while the card is open

    func testNewProcessBringsTheCardBack() async throws {
        let first = try startStranger()
        brew.killAll()
        let second = try startStranger()
        brew.confirmKillAll()
        XCTAssertEqual(
            Set(brew.killAllWarning?.map(\.pid) ?? []), [first.processIdentifier, second.processIdentifier])
        try await settle()
        XCTAssertEqual(killallCalls(), "")
        XCTAssertEqual(texts, [])

        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts.last, "2 processes stopped")
    }

    /// A stranger that got the PID of one from the card is a new process.
    func testReusedPIDIsANewProcess() async throws {
        madeUp = [made(pid: 99_990, startedAt: 1)]
        brew.killAll()
        madeUp = [made(pid: 99_990, startedAt: 2)]
        brew.confirmKillAll()
        XCTAssertEqual(brew.killAllWarning, madeUp)
        XCTAssertEqual(killallCalls(), "")
    }

    func testOthersEndedMeanwhile() async throws {
        let first = try startStranger(), second = try startStranger()
        brew.killAll()
        await end(first)
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ killall caffeinate", "1 process stopped"])
        XCTAssertFalse(second.isRunning)

        let third = try startStranger()
        brew.killAll()
        await end(third)
        brew.confirmKillAll()
        await waitForLines(4)
        XCTAssertEqual(texts.suffix(2), ["$ killall caffeinate", Self.nothingFound])
    }

    func testOursEndedMeanwhile() async throws {
        try startStranger()
        try startOurs()
        brew.killAll()
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        await wait("stopped") { !self.brew.isRunning }
        XCTAssertEqual(brew.killAllWarning?.count, 1)
        brew.confirmKillAll()
        await waitForLines(5)
        XCTAssertEqual(texts.suffix(2), ["$ killall caffeinate", "1 process stopped"])
    }

    // MARK: Processes that stay

    /// Root's `caffeinate` can't be started from a test.
    func testOtherUsersAreNotInTheWarningAndKeepRunning() async throws {
        madeUp = [made(pid: 99_990, userID: 0)]
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(3)
        XCTAssertEqual(texts, ["$ killall caffeinate", Self.nothingFound, "Still running: PID 99990 of root"])
    }

    func testProcessThatIgnoresTheSignal() async throws {
        let stubborn = try start("/bin/sh", ["-c", "trap '' TERM; exec caffeinate -i -t 60"])
        await wait("caffeinate") { self.list().contains { $0.pid == stubborn.processIdentifier } }
        try startStranger()
        brew.killAll()
        brew.confirmKillAll()
        await waitForLines(3)
        XCTAssertEqual(texts, [
            "$ killall caffeinate", "1 process stopped", "Still running: PID \(stubborn.processIdentifier)",
        ])
        XCTAssertTrue(stubborn.isRunning)
    }

    func testOursThatIgnoresTheSignalIsStillShownAsRunning() async throws {
        // As if the signal had no effect: this stand-in succeeds and doesn't send it.
        brew = makeBrew(killall: URL(filePath: "/usr/bin/true"))
        brew.settings.display = .auto
        try startOurs()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.killAll()
        await waitForLines(4)
        XCTAssertEqual(texts.suffix(2), ["$ killall caffeinate", "Still running: PID \(pid)"])
        XCTAssertTrue(brew.isRunning)
    }

    /// `killall` would end it, because it goes by the name a program was started under.
    func testAnotherProgramUnderTheSameNameIsNotTouched() async throws {
        let impostor = try start("/bin/bash", ["-c", "exec -a caffeinate sleep 60"])
        await wait("sleep") { self.list().contains { $0.pid == impostor.processIdentifier } }
        let line = "Nothing stopped: killall would also end PID \(impostor.processIdentifier), /bin/sleep"
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(texts, [line])

        // The same when it appears while the card is open.
        strangers.removeAll { $0 == impostor }
        defer { impostor.terminate() }
        let stranger = try startStranger()
        brew.killAll()
        XCTAssertNotNil(brew.killAllWarning)
        strangers.append(impostor)
        brew.confirmKillAll()
        XCTAssertEqual(texts, [line, line])
        try await settle()
        XCTAssertEqual(killallCalls(), "")
        XCTAssertTrue(impostor.isRunning)
        XCTAssertTrue(stranger.isRunning)
    }

    /// Both the file and the launch name are `caffeinate`. Only the folder gives it away.
    func testAnotherProgramInAFileOfTheSameNameIsNotTouched() async throws {
        let impostor = try startImpostor()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        brew.confirmKillAll()
        try await settle()
        XCTAssertEqual(killallCalls(), "")
        XCTAssertTrue(impostor.isRunning)
        XCTAssertEqual(texts, [
            "Nothing stopped: killall would also end PID \(impostor.processIdentifier), \(folder.realPath)/caffeinate",
        ])
    }

    // MARK: Failures

    func testKillallMissing() async throws {
        brew = makeBrew(killall: URL(filePath: "/nonexistent/program"))
        let stranger = try startStranger()
        for count in 1...2 {
            brew.killAll()
            brew.confirmKillAll()
            XCTAssertEqual(brew.log.count, count * 2, "It can be tried again")
            XCTAssertTrue(try XCTUnwrap(texts.last).hasPrefix("killall: "), texts.last ?? "")
        }
        XCTAssertTrue(stranger.isRunning)
    }

    func testKillallFails() async throws {
        brew = makeBrew(killall: URL(filePath: "/usr/bin/false"))
        let stranger = try startStranger()
        brew.killAll()
        brew.confirmKillAll()
        await waitForLines(3)
        XCTAssertEqual(texts, [
            "$ killall caffeinate", "killall: failed with exit code 1", "Still running: PID \(stranger.processIdentifier)",
        ])
    }

    func testUnreadableListNeverKills() async throws {
        let line = "Nothing stopped: can't read the process list. No list."
        let stranger = try startStranger()
        listError = NoList()
        brew.killAll()
        XCTAssertEqual(texts, [line])

        listError = nil
        brew.killAll()
        listError = NoList()
        brew.confirmKillAll()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(texts, [line, line])
        try await settle()
        XCTAssertEqual(killallCalls(), "")
        XCTAssertTrue(stranger.isRunning)
    }

    func testListUnreadableAfterwards() async throws {
        try startStranger()
        brew.killAll()
        brew.confirmKillAll()
        listError = NoList()
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ killall caffeinate", "Can't check what was stopped. No list."])
    }

    // MARK: Timing

    func testPressedTwiceRunsOnce() async throws {
        try startOurs()
        brew.killAll()
        brew.killAll()
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(killallCalls(), "caffeinate\n")
        // And it works again afterwards.
        brew.killAll()
        await wait("the second run") { self.killallCalls() == "caffeinate\ncaffeinate\n" }
    }

    func testRightAfterStop() async throws {
        let line = try startOurs()
        brew.stop()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(texts.filter { $0 == "[1]  + terminated \(line)" }.count, 1)
        XCTAssertFalse(texts.contains { $0.hasPrefix("Still running") || $0.hasPrefix("killall:") })
    }

    /// The old process may still be ending. It is ours too, so there is no warning about it.
    func testRightAfterRestart() async throws {
        try startOurs()
        brew.settings.diskSleep = false
        brew.restart()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(texts.suffix(2), ["$ killall caffeinate", "[1]  + terminated caffeinate -is -w \(getpid())"])
    }

    // MARK: The list

    func testListTellsWhoStartedAProcess() async throws {
        try startOurs()
        let ours = try XCTUnwrap(brew.run?.pid)
        // The shell stays the parent, as another app would.
        let shell = Process(), pipe = Pipe()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "caffeinate -i -t 60 & echo $!; wait"]
        shell.standardOutput = pipe
        try shell.run()
        defer { shell.terminate() }
        let text = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        let foreign = try XCTUnwrap(Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
        defer { kill(foreign, SIGTERM) }
        await wait("both") {
            let pids = self.running().map(\.pid)
            return pids.contains(ours) && pids.contains(foreign)
        }

        let list = running()
        let first = try XCTUnwrap(list.first { $0.pid == ours }), second = try XCTUnwrap(list.first { $0.pid == foreign })
        XCTAssertEqual(first.parentPID, getpid())
        XCTAssertEqual(first.commandLine, "caffeinate -ims -w \(getpid())")
        XCTAssertEqual(second.parentPID, shell.processIdentifier)
        XCTAssertEqual(second.commandLine, "caffeinate -i -t 60")
        for process in [first, second] {
            XCTAssertEqual(process.userID, getuid())
            XCTAssertEqual(process.path, "/usr/bin/caffeinate")
            XCTAssertTrue(process.isMatchedByKillall)
            XCTAssertEqual(Double(process.startedAt) / 1_000_000, Date().timeIntervalSince1970, accuracy: 10)
        }
    }

    func testListLeavesOutProgramsThatOnlyMentionIt() async throws {
        let longer = folder.appending(path: "caffeinate2")
        try FileManager.default.createSymbolicLink(at: longer, withDestinationURL: URL(filePath: "/bin/sleep"))
        let named = try start(longer.path, ["60"])
        let mentions = try start("/bin/sh", ["-c", "sleep 60; echo caffeinate", "/usr/bin/caffeinate"])
        try await settle()
        let pids = running().map(\.pid)
        XCTAssertFalse(pids.contains(named.processIdentifier))
        XCTAssertFalse(pids.contains(mentions.processIdentifier))
        XCTAssertTrue(named.isRunning && mentions.isRunning)
    }

    func testWhatKillallMatches() {
        XCTAssertTrue(made(arguments: ["caffeinate", "-i"]).isMatchedByKillall)
        XCTAssertTrue(made(arguments: ["/usr/bin/caffeinate"]).isMatchedByKillall)
        XCTAssertFalse(made(arguments: ["caffeinate2"]).isMatchedByKillall)
        XCTAssertFalse(made(arguments: ["/caffeinate/other"]).isMatchedByKillall)
        XCTAssertTrue(made(arguments: nil).isMatchedByKillall)
        XCTAssertFalse(made(path: "/bin/sleep", arguments: nil).isMatchedByKillall)
        XCTAssertTrue(made(path: nil, arguments: nil).isMatchedByKillall)
        XCTAssertFalse(made(userID: 0, arguments: ["caffeinate"]).isMatchedByKillall)
    }

    // MARK: The card

    func testCardText() {
        XCTAssertEqual(
            KillAllCard.title(count: 1), "This also stops a process that another app started, possibly Claude Code:")
        XCTAssertEqual(
            KillAllCard.title(count: 2), "This also stops 2 processes that other apps started, possibly Claude Code:")
        let processes = (1...5).map { made(pid: $0, arguments: ["/usr/bin/caffeinate", "-t", "300"]) }
        XCTAssertEqual(KillAllCard.lines(Array(processes.prefix(1))), ["1 caffeinate -t 300"])
        XCTAssertEqual(KillAllCard.lines(Array(processes.prefix(3))).count, 3)
        XCTAssertEqual(
            KillAllCard.lines(processes),
            ["1 caffeinate -t 300", "2 caffeinate -t 300", "3 caffeinate -t 300", "and 2 more"])
        XCTAssertEqual(KillAllCard.lines([made(pid: 1, arguments: ["caffeinate", "a\nb"])]), ["1 caffeinate a b"])
    }

    // MARK: Helpers

    private func makeBrew(killall: URL? = nil) -> Brew {
        Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            killall: killall ?? standInKillall(),
            listProcesses: { [unowned self] in
                if let listError { throw listError }
                return list()
            })
    }

    private func running() -> [CaffeinateProcess] {
        do { return try CaffeinateProcess.running() } catch { XCTFail("\(error)"); return [] }
    }

    /// The real list without anything this test didn't start.
    private func list() -> [CaffeinateProcess] {
        let foreign = Set(strangers.map(\.processIdentifier))
        let result = running().compactMap { process -> CaffeinateProcess? in
            if foreign.contains(process.pid) {
                return CaffeinateProcess(
                    pid: process.pid, parentPID: 1, userID: process.userID, path: process.path,
                    arguments: process.arguments, startedAt: process.startedAt)
            }
            return process.parentPID == getpid() && process.arguments?.contains("-w") == true ? process : nil
        }
        // The stand-in signals exactly these, and only children of this app get here.
        let pids = result.filter(\.isMatchedByKillall).map { "\($0.pid)\n" }.joined()
        try? pids.write(to: folder.appending(path: "pids"), atomically: true, encoding: .utf8)
        return result + madeUp
    }

    private func made(
        pid: Int32 = 1, userID: uid_t = getuid(), path: String? = "/usr/bin/caffeinate", arguments: [String]? = nil, startedAt: Int = 0
    ) -> CaffeinateProcess {
        CaffeinateProcess(pid: pid, parentPID: 1, userID: userID, path: path, arguments: arguments, startedAt: startedAt)
    }

    /// Exits with 1 when there is nothing to signal, like the real one.
    private func standInKillall() -> URL {
        let script = folder.appending(path: "killall")
        let text = """
            #!/bin/sh
            echo "$@" >> '\(folder.path)/killall.log'
            pids=$(cat '\(folder.path)/pids')
            [ -n "$pids" ] || exit 1
            kill -TERM $pids

            """
        XCTAssertNoThrow(try text.write(to: script, atomically: true, encoding: .utf8))
        XCTAssertNoThrow(try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path))
        return script
    }

    private func killallCalls() -> String {
        (try? String(contentsOf: folder.appending(path: "killall.log"), encoding: .utf8)) ?? ""
    }

    /// Returns the command as the pane shows it.
    @discardableResult
    private func startOurs() throws -> String {
        brew.start()
        return try XCTUnwrap(brew.run).settings.caffeinateLine
    }

    @discardableResult
    private func startStranger() throws -> Process { try start("/usr/bin/caffeinate", ["-i", "-t", "60"]) }

    /// The limits of 60 seconds end them even if the test crashes.
    private func start(_ program: String, _ arguments: [String]) throws -> Process {
        let process = try Process.run(URL(filePath: program), arguments: arguments)
        strangers.append(process)
        return process
    }

    /// A copy of `sleep`. macOS runs a copy of its own programs only after they are signed again.
    private func startImpostor() throws -> Process {
        let program = folder.appending(path: "caffeinate")
        try FileManager.default.copyItem(at: URL(filePath: "/bin/sleep"), to: program)
        let codesign = Process()
        codesign.executableURL = URL(filePath: "/usr/bin/codesign")
        codesign.arguments = ["--force", "--sign", "-", program.path]
        codesign.standardError = FileHandle.nullDevice
        try codesign.run()
        codesign.waitUntilExit()
        XCTAssertEqual(codesign.terminationStatus, 0)
        let process = try start(program.path, ["60"])
        usleep(200_000)
        XCTAssertTrue(process.isRunning)
        return process
    }

    private func end(_ process: Process) async {
        process.terminate()
        await wait("the end of \(process.processIdentifier)") { !process.isRunning }
    }

    private var texts: [String] { brew.log.map(\.text) }

    /// Long enough for the stand-in to have run and for its result to be in the pane.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }

    private func waitForLines(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await wait("\(count) lines", file: file, line: line) { self.brew.log.count >= count }
    }

    private func wait(
        _ what: String, file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool
    ) async {
        for _ in 0..<250 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Waited 5 seconds for: \(what). The pane: \(texts)", file: file, line: line)
    }
}

private extension URL {
    /// macOS names a running program without links in its path: /private/var, not /var.
    var realPath: String {
        guard let path = realpath(path, nil) else { return self.path }
        defer { free(path) }
        return String(cString: path)
    }
}
