import Foundation
import Observation

/// Starts and stops `caffeinate`, and remembers what the window shows about it.
/// It lives as long as the app, so closing the window changes nothing here.
@MainActor @Observable
final class Brew {
    /// One started `caffeinate`.
    struct Run {
        /// Tells this run's exit from the exit of an earlier one. A PID can't: macOS reuses them.
        let id: UUID
        let process: Process
        let settings: CaffeinateSettings
        let startedAt = Date()
        let pid: Int32

        /// The line under the title: the time so far, the limit if there is one, and the PID.
        func summary(at now: Date) -> String {
            let time = Self.clock(max(0, Int(now.timeIntervalSince(startedAt))))
            let limit = settings.limit == .none ? "" : " of " + Self.clock(settings.limit.rawValue)
            return "\(time)\(limit) · PID \(pid)"
        }

        /// 65 is "01:05" and 3665 is "1:01:05".
        static func clock(_ seconds: Int) -> String {
            let minutesAndSeconds = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
            return seconds < 3600 ? minutesAndSeconds : "\(seconds / 3600):" + minutesAndSeconds
        }
    }

    /// A line the terminal pane has already printed.
    struct Line: Identifiable, Equatable {
        let id: Int
        let text: String
        let isCommand: Bool
    }

    var settings = CaffeinateSettings()
    private(set) var run: Run?
    private(set) var log: [Line] = []

    private let caffeinate: URL
    private let pmset: URL
    private let watchedPID: Int32
    private var nextLineID = 0

    /// The paths have no default values, so a test can't turn the display off by accident.
    /// `caffeinate` watches this app, so it ends by itself when the app crashes or is force-quit.
    init(caffeinate: URL, pmset: URL, watchedPID: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.caffeinate = caffeinate
        self.pmset = pmset
        self.watchedPID = watchedPID
    }

    var isRunning: Bool { run != nil }

    /// The user's choices plus `-w`: what really runs.
    private var settingsToRun: CaffeinateSettings {
        var result = settings
        result.watchedPID = watchedPID
        return result
    }

    /// Only `caffeinate` itself is compared. Turning the display off is a one-time action, not a setting of the process.
    var needsRestart: Bool {
        guard let run else { return false }
        return run.settings.arguments != settingsToRun.arguments
    }

    /// The command the next click runs. Empty when it already runs.
    var nextCommand: String {
        isRunning && !needsRestart ? "" : settingsToRun.shellLine
    }

    /// Without `-w`: pasted into Terminal, it would end that command together with this app.
    var commandToCopy: String { settings.shellLine }

    func start() {
        guard run == nil else { return }
        let settings = settingsToRun
        printCommand(settings.shellLine)

        let id = UUID()
        let process = Self.process(caffeinate, settings.arguments)
        // Set before the launch, so even an instant exit can't be missed. Called on a background thread.
        process.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            let wasKilled = process.terminationReason == .uncaughtSignal
            Task { @MainActor in self?.finished(id, status: status, wasKilled: wasKilled) }
        }
        do {
            try process.run()
        } catch {
            // Without caffeinate the display stays on too: the Mac could fall asleep behind it.
            printOutput("caffeinate: \(error.localizedDescription)")
            return
        }
        let run = Run(id: id, process: process, settings: settings, pid: process.processIdentifier)
        self.run = run
        printOutput("[1] \(run.pid)")
        if settings.display == .offNow { runDisplaySleep() }
    }

    /// Only sends the signal. The window goes to stopped when the process is really gone.
    func stop() {
        guard let run else { return }
        printCommand("kill \(run.pid)")
        end(run)
    }

    func restart() {
        guard let run else { return }
        printCommand("kill \(run.pid)")
        end(run)
        // From here on the old process's exit belongs to no run, so it is ignored.
        self.run = nil
        start()
    }

    func turnDisplayOff() {
        printCommand("pmset displaysleepnow")
        runDisplaySleep()
    }

    /// `-w` would end it too. This does it at once and doesn't depend on that.
    func stopBeforeQuit() {
        if let run { end(run) }
    }

    /// `Process` signals only its own child and does nothing when that has already exited,
    /// so a stranger that got the same PID is safe.
    private func end(_ run: Run) {
        run.process.terminate()
    }

    private func finished(_ id: UUID, status: Int32, wasKilled: Bool) {
        guard let run, run.id == id else { return }
        let ending = switch (wasKilled, status) {
        case (true, SIGTERM): "terminated"
        case (true, SIGKILL): "killed    "
        case (true, _): "signal \(status)"
        case (false, 0): "done      "
        case (false, _): "exit \(status)"
        }
        printOutput("[1]  + \(ending) \(run.settings.caffeinateLine)")
        self.run = nil
    }

    private func runDisplaySleep() {
        let process = Self.process(pmset, ["displaysleepnow"])
        process.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            guard status != 0 else { return }
            Task { @MainActor in self?.printOutput("pmset: failed with exit code \(status)") }
        }
        do {
            try process.run()
        } catch {
            printOutput("pmset: \(error.localizedDescription)")
        }
    }

    private static func process(_ program: URL, _ arguments: [String]) -> Process {
        let process = Process()
        process.executableURL = program
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    private func printCommand(_ text: String) { add("$ " + text, isCommand: true) }
    private func printOutput(_ text: String) { add(text, isCommand: false) }

    private func add(_ text: String, isCommand: Bool) {
        log.append(Line(id: nextLineID, text: text, isCommand: isCommand))
        nextLineID += 1
        // The design keeps the last 40 lines.
        if log.count > 40 { log.removeFirst() }
    }
}
