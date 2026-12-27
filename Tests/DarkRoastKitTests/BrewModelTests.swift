import XCTest
@testable import DarkRoastKit

/// Pretends to be macOS and remembers what it was asked to run.
final class FakeShell: SystemShell {
    final class Child: RunningProcess {
        let pid: Int32
        let onExit: @Sendable (ProcessEnd) -> Void
        init(pid: Int32, onExit: @escaping @Sendable (ProcessEnd) -> Void) {
            self.pid = pid
            self.onExit = onExit
        }
        func terminate() { onExit(.signalled) }
    }

    var launched: [[String]] = []
    var commands: [String] = []
    var children: [Child] = []
    var psOutput = ""
    var killallResult = CommandResult(status: 0, output: "")

    func launchCaffeinate(_ arguments: [String], onExit: @escaping @Sendable (ProcessEnd) -> Void) throws -> RunningProcess {
        launched.append(arguments)
        let child = Child(pid: Int32(100 + launched.count), onExit: onExit)
        children.append(child)
        return child
    }

    func run(_ path: String, _ arguments: [String]) async -> CommandResult {
        if path == "/bin/ps" { return CommandResult(status: 0, output: psOutput) }
        commands.append(([path] + arguments).joined(separator: " "))
        return path == "/usr/bin/killall" ? killallResult : CommandResult(status: 0, output: "")
    }
}

@MainActor
func waitUntil(_ what: String, timeout: TimeInterval = 5, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return XCTFail("Timed out waiting until \(what)") }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
final class BrewModelTests: XCTestCase {
    func testStartRunsCaffeinateAndTurnsTheDisplayOff() async {
        let shell = FakeShell()
        let model = BrewModel(shell: shell)
        model.start()
        XCTAssertTrue(model.isRunning)
        XCTAssertEqual(shell.launched, [["-ims"]])
        await waitUntil("pmset ran") { shell.commands == ["/usr/bin/pmset displaysleepnow"] }
        XCTAssertEqual(model.log.map(\.text), ["caffeinate -ims & pmset displaysleepnow", "[1] 101"])
    }

    func testStopKillsByPID() async {
        let model = BrewModel(shell: FakeShell())
        model.settings.display = .auto
        model.start()
        model.stop()
        await waitUntil("stopped") { !model.isRunning }
        XCTAssertEqual(model.log.suffix(2).map(\.text), ["kill 101", "[1]  + terminated caffeinate -ims"])
    }

    func testRestartAppliesNewSettings() async {
        let shell = FakeShell()
        let model = BrewModel(shell: shell)
        model.start()
        XCTAssertFalse(model.needsRestart)
        model.settings.display = .keepOn
        XCTAssertTrue(model.needsRestart)
        model.restart()
        await waitUntil("restarted") { model.run?.pid == 102 }
        XCTAssertEqual(shell.launched, [["-ims"], ["-dims"]])
        XCTAssertFalse(model.needsRestart)
    }

    func testTimeLimitRunningOutGoesBackToIdle() async {
        let shell = FakeShell()
        let model = BrewModel(shell: shell)
        model.settings.hours = 1
        model.start()
        shell.children[0].onExit(.exited(0))
        await waitUntil("finished") { !model.isRunning }
        XCTAssertEqual(model.log.last?.text, "[1]  + done       caffeinate -ims -t 3600")
    }

    func testKillAllAsksBeforeStoppingAnotherAppsProcess() async {
        let shell = FakeShell()
        shell.psOutput = "101 /usr/bin/caffeinate -ims\n900 caffeinate -i -t 300"
        let model = BrewModel(shell: shell)
        model.settings.display = .auto
        model.start()
        await model.requestKillAll()
        XCTAssertEqual(model.othersToConfirm.map(\.pid), [900])
        XCTAssertEqual(shell.commands, [])

        model.cancelKillAll()
        XCTAssertTrue(model.othersToConfirm.isEmpty)
        XCTAssertEqual(shell.commands, [])

        await model.requestKillAll()
        await model.killAll()
        XCTAssertEqual(shell.commands, ["/usr/bin/killall caffeinate"])
        XCTAssertEqual(model.log.last?.text, "1 other process stopped")
    }

    func testKillAllDoesNotAskAboutOurOwnProcess() async {
        let shell = FakeShell()
        shell.psOutput = "101 /usr/bin/caffeinate -ims"
        let model = BrewModel(shell: shell)
        model.settings.display = .auto
        model.start()
        await model.requestKillAll()
        XCTAssertTrue(model.othersToConfirm.isEmpty)
        XCTAssertEqual(shell.commands, ["/usr/bin/killall caffeinate"])
    }
}
