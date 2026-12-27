import Foundation
import Observation

struct LogLine: Identifiable, Equatable {
    let id: Int
    let text: String
    let isCommand: Bool
}

/// The app's whole state: the user's choices, the running process and the terminal log.
@MainActor
@Observable
final class BrewModel {
    struct Run {
        let id: UUID
        let process: RunningProcess
        let settings: CaffeinateSettings
        let startedAt: Date
        var pid: Int32 { process.pid }
    }

    var settings = CaffeinateSettings()
    var isOnBattery = false
    private(set) var run: Run?
    private(set) var log: [LogLine] = []
    /// Processes from other apps that Kill all would stop too. Not empty = waiting for an answer.
    private(set) var othersToConfirm: [CaffeinateProcess] = []

    @ObservationIgnored private let shell: SystemShell
    @ObservationIgnored private var restartWhenStopped = false
    @ObservationIgnored private var nextLineID = 0

    init(shell: SystemShell = MacShell()) {
        self.shell = shell
    }

    var isRunning: Bool { run != nil }

    /// Turning the display off is a one-time action, so only the caffeinate part matters here.
    var needsRestart: Bool {
        guard let run else { return false }
        return run.settings.arguments != settings.arguments
    }

    /// The command that the next click on Start or Restart runs.
    var preview: String {
        isRunning && !needsRestart ? "" : settings.fullCommand
    }

    var hint: String {
        if needsRestart { return "Settings changed. Restart to apply them." }
        if settings.hasNoFlags { return "With no flags, caffeinate works the same as -i." }
        if isOnBattery && settings.systemSleep { return "On battery, -s has no effect. It works only on AC power." }
        switch settings.display {
        case .offNow: return "Turns the display off on Start. The Mac locks if Lock Screen settings require a password."
        case .keepOn: return "Keeps the display on. Adds the -d flag."
        case .auto: return "The display sleeps on its usual schedule."
        }
    }

    func start() {
        guard run == nil else { return }
        let settings = settings
        command(settings.fullCommand)
        // Ties the exit callback to this run, so a late one can't end the next run.
        let id = UUID()
        do {
            let process = try shell.launchCaffeinate(settings.arguments) { [weak self] end in
                Task { @MainActor in self?.finished(id, end) }
            }
            run = Run(id: id, process: process, settings: settings, startedAt: Date())
            output("[1] \(process.pid)")
        } catch {
            output("caffeinate: \(error.localizedDescription)")
            return
        }
        if settings.display == .offNow { Task { await sleepDisplay() } }
    }

    func stop() {
        guard let run else { return }
        command("kill \(run.pid)")
        run.process.terminate()
    }

    func restart() {
        // The new process starts in finished(), once the old one is really gone.
        restartWhenStopped = true
        stop()
    }

    func turnDisplayOff() async {
        command("pmset displaysleepnow")
        await sleepDisplay()
    }

    /// Runs `killall` right away, or asks first if it would hit another app's process.
    func requestKillAll() async {
        let others = await shell.caffeinateProcesses().filter { $0.pid != run?.pid }
        if others.isEmpty {
            await killAll()
        } else {
            othersToConfirm = others
        }
    }

    func cancelKillAll() {
        othersToConfirm = []
    }

    func killAll() async {
        let others = othersToConfirm.count
        othersToConfirm = []
        restartWhenStopped = false
        command("killall caffeinate")
        let result = await shell.run("/usr/bin/killall", ["caffeinate"])
        if !result.output.isEmpty {
            output(result.output)
        } else if result.status == 0 && others > 0 {
            output("\(others) other \(others == 1 ? "process" : "processes") stopped")
        }
    }

    /// On quit: without this, caffeinate would keep the Mac awake with no app left to stop it.
    func stopBeforeQuit() {
        run?.process.terminate()
    }

    private func sleepDisplay() async {
        let result = await shell.run("/usr/bin/pmset", ["displaysleepnow"])
        if result.status != 0 { output("pmset: " + (result.output.isEmpty ? "exit \(result.status)" : result.output)) }
    }

    private func finished(_ id: UUID, _ end: ProcessEnd) {
        guard let run, run.id == id else { return }
        let name = run.settings.caffeinateCommand
        switch end {
        case .signalled: output("[1]  + terminated \(name)")
        case .exited(0): output("[1]  + done       \(name)")
        case .exited(let status): output("[1]  + exit \(status)     \(name)")
        }
        self.run = nil
        if restartWhenStopped {
            restartWhenStopped = false
            start()
        }
    }

    private func command(_ text: String) { append(text, isCommand: true) }
    private func output(_ text: String) { append(text, isCommand: false) }

    private func append(_ text: String, isCommand: Bool) {
        log.append(LogLine(id: nextLineID, text: text, isCommand: isCommand))
        nextLineID += 1
        if log.count > 200 { log.removeFirst(log.count - 200) }
    }
}
