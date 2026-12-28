import XCTest
@testable import DarkRoast

/// Signals only processes that a test started: the list is the real one, cut down to those, and every signal is checked
/// against them once more. The signals themselves are real.
@MainActor
final class KillAllTests: XCTestCase {
    private var folder: URL!
    private var brew: Brew!
    /// Processes that play other apps' `caffeinate`. Really they are children of this app, so their parent is changed in the list.
    private var strangers: [Process] = []
    /// Added to the list as they are: processes that a test can't start for real.
    private var madeUp: [CaffeinateProcess] = []
    private var listError: Error?
    /// Takes the place of the real signal.
    private var answer: CaffeinateProcess.Signal?
    private var signaled: [Int32] = []

    private struct NoList: LocalizedError { var errorDescription: String? { "No list." } }

    private static let nothingFound = "Nothing to stop: no caffeinate of yours is running"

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
        try await settle()
        XCTAssertEqual(texts, [Self.nothingFound], "No command, because none has run")
    }

    /// Looks the same as Stop, and nothing says that something went wrong.
    func testOnlyOurs() async throws {
        let line = try startOurs()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertTrue(brew.isRunning, "It is running until it is really gone")
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(texts.suffix(2), ["$ kill \(pid)", "[1]  + terminated \(line)"])
    }

    func testOnlyOneOfAnotherApp() async throws {
        let stranger = try startStranger()
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.map(\.pid), [stranger.processIdentifier])
        XCTAssertEqual(texts, [])
        XCTAssertEqual(signaled, [])

        brew.confirmKillAll()
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ kill \(stranger.processIdentifier)", "1 process stopped"])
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
        XCTAssertEqual(signaled, [])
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
        let pids = [stranger.processIdentifier, try XCTUnwrap(brew.run?.pid)]
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.map(\.pid), [stranger.processIdentifier], "Ours is not in the warning")
        brew.confirmKillAll()
        await waitForLines(5)
        XCTAssertEqual(Set(signaled), Set(pids))
        XCTAssertEqual(texts.suffix(3), [command, "[1]  + terminated \(line)", "1 other process stopped"])
        XCTAssertFalse(brew.isRunning)
        XCTAssertFalse(stranger.isRunning)
    }

    func testSeveralOthers() async throws {
        for _ in 0..<3 { try startStranger() }
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.count, 3)
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(signaled.count, 3)
        XCTAssertEqual(texts, [command, "3 processes stopped"])
    }

    // MARK: Changes while the card is open

    func testNewProcessBringsTheCardBack() async throws {
        let first = try startStranger()
        brew.killAll()
        XCTAssertFalse(brew.killAllListChanged)
        let second = try startStranger()
        brew.confirmKillAll()
        XCTAssertTrue(brew.killAllListChanged)
        XCTAssertEqual(
            Set(brew.killAllWarning?.map(\.pid) ?? []), [first.processIdentifier, second.processIdentifier])
        try await settle()
        XCTAssertEqual(signaled, [])
        XCTAssertEqual(texts, [])

        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts.last, "2 processes stopped")
    }

    /// The second press was made before the card showed the new list.
    func testOnlyTheListOnTheCardIsConfirmed() async throws {
        let first = try startStranger()
        brew.killAll()
        let old = try XCTUnwrap(brew.killAllWarning)
        let second = try startStranger()
        let pids: Set = [first.processIdentifier, second.processIdentifier]
        for _ in 0..<2 {
            brew.confirmKillAll(shown: old)
            XCTAssertEqual(Set(brew.killAllWarning?.map(\.pid) ?? []), pids)
            XCTAssertTrue(brew.killAllListChanged)
            XCTAssertEqual(signaled, [])
        }
        brew.confirmKillAll(shown: try XCTUnwrap(brew.killAllWarning))
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(2)
        XCTAssertEqual(Set(signaled), pids)
    }

    func testCardOpenedAgainAfterCancelIsAFirstOne() async throws {
        madeUp = [made(pid: 1, arguments: ["caffeinate"])]
        brew.killAll()
        madeUp.append(made(pid: 2, arguments: ["caffeinate"]))
        brew.confirmKillAll()
        XCTAssertTrue(brew.killAllListChanged)
        brew.cancelKillAll()
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning, madeUp)
        XCTAssertFalse(brew.killAllListChanged)
        XCTAssertEqual(signaled, [])
    }

    /// A stranger that got the PID of one from the card is a new process.
    func testReusedPIDIsANewProcess() async throws {
        madeUp = [made(pid: 99_990, startedAt: 1)]
        brew.killAll()
        madeUp = [made(pid: 99_990, startedAt: 2)]
        brew.confirmKillAll()
        XCTAssertEqual(brew.killAllWarning, madeUp)
        XCTAssertEqual(signaled, [])
    }

    func testOthersEndedMeanwhile() async throws {
        let first = try startStranger(), second = try startStranger()
        brew.killAll()
        await end(first)
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ kill \(second.processIdentifier)", "1 process stopped"])

        let third = try startStranger()
        try await settle()
        brew.killAll()
        await end(third)
        brew.confirmKillAll()
        try await settle()
        XCTAssertEqual(texts.count, 3)
        XCTAssertEqual(texts.last, Self.nothingFound)
    }

    func testOursEndedMeanwhile() async throws {
        let stranger = try startStranger()
        try startOurs()
        brew.killAll()
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        await wait("stopped") { !self.brew.isRunning }
        XCTAssertEqual(brew.killAllWarning?.count, 1)
        brew.confirmKillAll()
        await waitForLines(5)
        XCTAssertEqual(texts.suffix(2), ["$ kill \(stranger.processIdentifier)", "1 process stopped"])
    }

    // MARK: Processes that stay

    /// Root's `caffeinate` can't be started from a test.
    func testOtherUsersAreNotInTheWarningAndKeepRunning() async throws {
        madeUp = [made(pid: 99_990, userID: 0)]
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await waitForLines(2)
        XCTAssertEqual(texts, [Self.nothingFound, "Still running: PID 99990 of root"])
        XCTAssertEqual(signaled, [])
    }

    func testProcessThatIgnoresTheSignal() async throws {
        let stubborn = try start("/bin/sh", ["-c", "trap '' TERM; exec caffeinate -i -t 60"])
        await wait("caffeinate") { self.list().contains { $0.pid == stubborn.processIdentifier } }
        try startStranger()
        brew.killAll()
        brew.confirmKillAll()
        await waitForLines(3)
        XCTAssertEqual(texts, [
            command, "1 process stopped", "Still running: PID \(stubborn.processIdentifier)",
        ])
        XCTAssertTrue(stubborn.isRunning)
    }

    func testOursThatIgnoresTheSignalIsStillShownAsRunning() async throws {
        // As if it ignored the signal: nothing is sent.
        answer = .sent
        try startOurs()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.killAll()
        await waitForLines(4)
        XCTAssertEqual(texts.suffix(2), ["$ kill \(pid)", "Still running: PID \(pid)"])
        XCTAssertTrue(brew.isRunning)
    }

    /// It may have started right after the check. The user hasn't agreed to end it.
    func testProcessStartedAfterTheCheckKeepsRunning() async throws {
        try startOurs()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.killAll()
        let late = try startStranger()
        await waitForLines(5)
        XCTAssertEqual(signaled, [pid])
        XCTAssertEqual(texts.last, "Still running: PID \(late.processIdentifier)")
        XCTAssertTrue(late.isRunning)
    }

    func testCaffeinateUnderAnotherNameIsStopped() async throws {
        let program = folder.appending(path: "awake")
        try FileManager.default.createSymbolicLink(at: program, withDestinationURL: URL(filePath: "/usr/bin/caffeinate"))
        let hidden = try start(program.path, ["-i", "-t", "60"])
        await wait("caffeinate") { self.list().contains { $0.pid == hidden.processIdentifier } }
        brew.killAll()
        XCTAssertEqual(brew.killAllWarning?.map(\.commandLine), ["caffeinate -i -t 60"])
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts, ["$ kill \(hidden.processIdentifier)", "1 process stopped"])
    }

    /// One has the file name and the launch name, the other one only the launch name.
    func testOtherProgramsNamedCaffeinateAreLeftAlone() async throws {
        let sameFile = try startImpostor()
        let sameName = try start("/bin/bash", ["-c", "exec -a caffeinate sleep 60"])
        try await settle()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        try await settle()
        XCTAssertEqual(signaled, [])
        XCTAssertEqual(texts, [Self.nothingFound])
        XCTAssertTrue(sameFile.isRunning)
        XCTAssertTrue(sameName.isRunning)
    }

    // MARK: The signal

    func testSignalGoesOnlyToTheProcessFromTheList() async throws {
        let stranger = try startStranger()
        await wait("caffeinate") { !self.list().isEmpty }
        let real = try XCTUnwrap(list().first)
        // As if the PID had gone to another caffeinate since.
        let earlier = made(pid: real.pid, startedAt: real.startedAt - 1)
        XCTAssertEqual(earlier.terminate(), .gone)

        // The PID and the start time are right, but it is another program.
        let impostor = try startImpostor()
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, impostor.processIdentifier]
        XCTAssertEqual(sysctl(&query, 4, &info, &size, nil, 0), 0)
        let time = info.kp_proc.p_un.__p_starttime
        let other = made(pid: impostor.processIdentifier, startedAt: Int(time.tv_sec) * 1_000_000 + Int(time.tv_usec))
        XCTAssertEqual(other.terminate(), .gone)

        try await settle()
        XCTAssertTrue(stranger.isRunning)
        XCTAssertTrue(impostor.isRunning)

        XCTAssertEqual(real.terminate(), .sent)
        await wait("the end") { !stranger.isRunning }
        XCTAssertEqual(real.terminate(), .gone)
    }

    /// 0 would end this app and everything it started, -1 every process of this user.
    func testSignalNeverGoesToGroupsOrThisApp() {
        for pid in [-1, 0, 1, getpid()] { XCTAssertEqual(made(pid: pid).terminate(), .failed(EINVAL)) }
    }

    // MARK: Failures

    func testSignalFails() async throws {
        let stranger = try startStranger()
        let pid = stranger.processIdentifier
        answer = .failed(EPERM)
        brew.killAll()
        brew.confirmKillAll()
        await waitForLines(2)
        XCTAssertEqual(texts, ["kill \(pid): Operation not permitted", "Still running: PID \(pid)"], "No command, none was sent")

        try await settle()
        answer = nil
        brew.killAll()
        brew.confirmKillAll()
        await waitForLines(4)
        XCTAssertEqual(texts.suffix(2), ["$ kill \(pid)", "1 process stopped"], "It can be tried again")
    }

    /// It ends between the second look at the list and the signal.
    func testGoneRightBeforeTheSignal() async throws {
        try startStranger()
        answer = .gone
        brew.killAll()
        brew.confirmKillAll()
        XCTAssertEqual(texts, [Self.nothingFound])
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
        XCTAssertEqual(signaled, [])
        XCTAssertTrue(stranger.isRunning)
    }

    func testListUnreadableAfterwards() async throws {
        try startStranger()
        brew.killAll()
        brew.confirmKillAll()
        listError = NoList()
        await waitForLines(2)
        XCTAssertEqual(texts, [command, "Can't check what was stopped. No list."])
    }

    // MARK: Timing

    func testPressedTwiceRunsOnce() async throws {
        try startOurs()
        let pid = try XCTUnwrap(brew.run?.pid)
        brew.killAll()
        brew.killAll()
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(signaled, [pid])
        // And it works again afterwards.
        brew.killAll()
        XCTAssertEqual(texts.last, Self.nothingFound)
    }

    func testRightAfterStop() async throws {
        let line = try startOurs()
        brew.stop()
        brew.killAll()
        XCTAssertNil(brew.killAllWarning)
        await wait("stopped") { !self.brew.isRunning }
        try await settle()
        XCTAssertEqual(texts.filter { $0 == "[1]  + terminated \(line)" }.count, 1)
        XCTAssertFalse(texts.contains { $0.hasPrefix("Still running") || $0.hasPrefix("kill ") })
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
        XCTAssertEqual(texts.suffix(2), [command, "[1]  + terminated caffeinate -is -w \(getpid())"])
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
            XCTAssertTrue(process.isMine)
            XCTAssertEqual(Double(process.startedAt) / 1_000_000, Date().timeIntervalSince1970, accuracy: 10)
        }
    }

    /// The list the app itself uses. Without it Kill all would never warn. Kill all must never run on this `Brew`.
    func testTheAppUsesTheRealList() throws {
        let stranger = try startStranger()
        let list = try AppDelegate().brew.listProcesses()
        XCTAssertTrue(list.contains { $0.pid == stranger.processIdentifier })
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

    // MARK: The card

    func testCardText() {
        XCTAssertEqual(
            KillAllCard.title(count: 1, listChanged: false),
            "This also stops a process that another app started, possibly Claude Code:")
        XCTAssertEqual(
            KillAllCard.title(count: 2, listChanged: false),
            "This also stops 2 processes that other apps started, possibly Claude Code:")
        XCTAssertEqual(
            KillAllCard.title(count: 1, listChanged: true),
            "The list has changed, so nothing was stopped. It now has a process that another app started:")
        XCTAssertEqual(
            KillAllCard.title(count: 2, listChanged: true),
            "The list has changed, so nothing was stopped. It now has 2 processes that other apps started:")
        let processes = (1...5).map { made(pid: $0, arguments: ["/usr/bin/caffeinate", "-t", "300"]) }
        XCTAssertEqual(KillAllCard.lines(Array(processes.prefix(1))), ["1 caffeinate -t 300"])
        XCTAssertEqual(KillAllCard.lines(Array(processes.prefix(3))).count, 3)
        XCTAssertEqual(
            KillAllCard.lines(processes),
            ["1 caffeinate -t 300", "2 caffeinate -t 300", "3 caffeinate -t 300", "and 2 more"])
        XCTAssertEqual(KillAllCard.lines([made(pid: 1, arguments: ["caffeinate", "a\nb"])]), ["1 caffeinate a b"])
    }

    // MARK: Helpers

    private func makeBrew() -> Brew {
        Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in
                if let listError { throw listError }
                return list()
            },
            terminate: { [unowned self] process in
                let isFromTest = strangers.contains { $0.processIdentifier == process.pid } || brew.run?.pid == process.pid
                    || process.parentPID == getpid()
                guard isFromTest else {
                    XCTFail("The test didn't start PID \(process.pid)")
                    return .gone
                }
                let result = answer ?? process.terminate()
                if result == .sent { signaled.append(process.pid) }
                return result
            },
            play: { _ in })
    }

    /// The line for exactly the signals that were sent.
    private var command: String { "$ kill " + signaled.map(String.init).joined(separator: " ") }

    private func running() -> [CaffeinateProcess] {
        do { return try CaffeinateProcess.running() } catch { XCTFail("\(error)"); return [] }
    }

    /// The real list without anything this test didn't start.
    private func list() -> [CaffeinateProcess] {
        let foreign = Set(strangers.map(\.processIdentifier))
        let result = running().compactMap { process -> CaffeinateProcess? in
            if foreign.contains(process.pid) {
                return CaffeinateProcess(
                    pid: process.pid, parentPID: 1, userID: process.userID, arguments: process.arguments,
                    startedAt: process.startedAt)
            }
            return process.parentPID == getpid() && process.arguments?.contains("-w") == true ? process : nil
        }
        return result + madeUp
    }

    private func made(
        pid: Int32 = 1, userID: uid_t = getuid(), arguments: [String]? = nil, startedAt: Int = 0
    ) -> CaffeinateProcess {
        CaffeinateProcess(pid: pid, parentPID: 1, userID: userID, arguments: arguments, startedAt: startedAt)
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

    /// Long enough for the result to be in the pane, if nothing ignores the signal.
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

private extension Brew {
    /// A press on a card that shows the latest list.
    func confirmKillAll() { confirmKillAll(shown: killAllWarning ?? []) }
}
