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
        /// `caffeinate -t` doesn't count the time the Mac sleeps, and neither does this clock.
        let started = SuspendingClock.now
        let pid: Int32

        /// The line under the title: the time so far, the limit if there is one, and the PID.
        func summary(at now: SuspendingClock.Instant) -> String {
            let elapsed = max(0, Int(started.duration(to: now).components.seconds))
            guard settings.limit != .none else { return "\(Self.clock(elapsed)) · PID \(pid)" }
            // `caffeinate` lets the Mac sleep when the limit is over, but exits later: after 252 seconds with `-t 240`.
            let limit = settings.limit.seconds
            // The PID goes in as text: as a number it would get a separator, as in "12,345".
            return String(localized: "\(Self.clock(min(elapsed, limit))) of \(Self.clock(limit)) · PID \(String(pid))")
        }

        /// When the time in the summary changes next.
        func nextSecond(after now: SuspendingClock.Instant) -> SuspendingClock.Instant {
            started.advanced(by: .seconds(max(0, started.duration(to: now).components.seconds) + 1))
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

    var settings = CaffeinateSettings() {
        didSet {
            if case .custom = settings.limit { return }
            lastPreset = settings.limit
        }
    }
    /// The number in the hours field. It stays there when a preset is picked.
    private(set) var typedHours: Hours?
    /// What the time goes back to when the hours field is emptied.
    private var lastPreset = TimeLimit.none
    private(set) var run: Run?
    private(set) var log: [Line] = []
    /// The processes of other apps that Kill all would end too. Nil when there is nothing to confirm.
    private(set) var killAllWarning: [CaffeinateProcess]?
    /// The warning came back after a confirmation, because its list had a new process.
    private(set) var killAllListChanged = false

    private let caffeinate: URL
    private let pmset: URL
    /// Not private, so a test can check which list the app uses. It only reads.
    let listProcesses: () throws -> [CaffeinateProcess]
    private let terminate: (CaffeinateProcess) -> CaffeinateProcess.Signal
    private let play: (Sound) -> Void
    private let watchedPID: Int32
    private var isKillingAll = false
    private var nextLineID = 0

    /// The programs, the list, the signal and the sound have no default values, so a test can't turn the display off,
    /// end other apps' processes or play aloud by accident.
    /// `caffeinate` watches this app, so it ends by itself when the app crashes or is force-quit.
    init(
        caffeinate: URL, pmset: URL, listProcesses: @escaping () throws -> [CaffeinateProcess],
        terminate: @escaping (CaffeinateProcess) -> CaffeinateProcess.Signal, play: @escaping (Sound) -> Void,
        watchedPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) {
        self.caffeinate = caffeinate
        self.pmset = pmset
        self.listProcesses = listProcesses
        self.terminate = terminate
        self.play = play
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

    func typeHours(_ hours: Hours?) {
        typedHours = hours
        settings.limit = hours.map { .custom($0) } ?? lastPreset
    }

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
            printOutput("caffeinate: \(Self.english(error))")
            return
        }
        let run = Run(id: id, process: process, settings: settings, pid: process.processIdentifier)
        self.run = run
        printOutput("[1] \(run.pid)")
        if settings.display == .offNow { runDisplaySleep() }
        play(.start)
    }

    /// Only sends the signal. The window goes to stopped when the process is really gone.
    func stop() {
        guard let run else { return }
        printCommand("kill \(run.pid)")
        end(run)
        play(.stop)
    }

    func restart() {
        guard let run else { return }
        printCommand("kill \(run.pid)")
        end(run)
        // Without the sound of Stop: `start` plays its own.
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

    // MARK: Kill all

    /// Ends every `caffeinate` of this user. Asks first if other apps started any of them.
    func killAll() {
        guard killAllWarning == nil else { return }
        killAll(unlessNewSince: [])
    }

    /// `shown` is the list on the card that was pressed. The card can be behind `killAllWarning`: a press that waited
    /// while the app was busy was made for the old list.
    func confirmKillAll(shown: [CaffeinateProcess]) {
        guard killAllWarning != nil else { return }
        killAllWarning = nil
        killAll(unlessNewSince: shown)
    }

    func cancelKillAll() { killAllWarning = nil }

    /// `shown` is what the user has already agreed to end. A process that isn't in it brings the warning back.
    private func killAll(unlessNewSince shown: [CaffeinateProcess]) {
        guard !isKillingAll else { return }
        let targets: [CaffeinateProcess]
        do {
            targets = try listProcesses().filter(\.isMine)
        } catch {
            // Without the list there is no way to warn, so it doesn't kill.
            printOutput("Nothing stopped: can't read the process list. \(Self.english(error))")
            return
        }
        // Only this app's own processes are its children.
        let foreign = targets.filter { $0.parentPID != getpid() }
        let agreed = Set(shown.map(\.id))
        if foreign.contains(where: { !agreed.contains($0.id) }) {
            killAllWarning = foreign
            killAllListChanged = !shown.isEmpty
        } else {
            end(targets)
        }
    }

    private func end(_ targets: [CaffeinateProcess]) {
        let results = targets.map { (process: $0, signal: terminate($0)) }
        let signaled = results.filter { $0.signal == .sent }.map(\.process)
        if !signaled.isEmpty {
            printCommand("kill " + signaled.map { String($0.pid) }.joined(separator: " "))
            play(.stop)
        } else if results.allSatisfy({ $0.signal == .gone }) {
            printOutput("Nothing to stop: no caffeinate of yours is running")
        }
        for case let (process, .failed(code)) in results {
            printOutput("kill \(process.pid): \(String(cString: strerror(code)))")
        }
        let ownRun = run.flatMap { run in signaled.contains { $0.pid == run.pid } ? run.id : nil }
        isKillingAll = true
        Task { await reportEnd(of: signaled, ownRun: ownRun) }
    }

    /// The signal only asks a process to end. What really ended is known from the list afterwards.
    private func reportEnd(of signaled: [CaffeinateProcess], ownRun: UUID?) async {
        defer { isKillingAll = false }
        let signaledIDs = Set(signaled.map(\.id))
        var left: [CaffeinateProcess]
        do {
            let deadline = ContinuousClock.now + .seconds(2)
            while true {
                left = try listProcesses()
                let isOver = !left.contains { signaledIDs.contains($0.id) } && (ownRun == nil || run?.id != ownRun)
                if isOver || ContinuousClock.now > deadline { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
        } catch {
            printOutput("Can't check what was stopped. \(Self.english(error))")
            return
        }

        // Our own process has its line from finished(_:status:wasKilled:) already.
        let ownEnded = ownRun != nil && run?.id != ownRun
        let leftIDs = Set(left.map(\.id))
        let ended = signaled.filter { !leftIDs.contains($0.id) && !(ownEnded && $0.parentPID == getpid()) }
        if !ended.isEmpty {
            printOutput("\(ended.count) \(ownEnded ? "other " : "")\(ended.count == 1 ? "process" : "processes") stopped")
        }
        // Also other users' processes and those that started after the check, but not one the user has just started here.
        let stillRunning = left.filter { signaledIDs.contains($0.id) || $0.parentPID != getpid() }
        if !stillRunning.isEmpty { printOutput("Still running: " + Self.describe(stillRunning)) }
    }

    private static func describe(_ processes: [CaffeinateProcess]) -> String {
        let shown = processes.prefix(3).map { process in
            guard !process.isMine else { return "PID \(process.pid)" }
            let user = getpwuid(process.userID).map { String(cString: $0.pointee.pw_name) } ?? "user \(process.userID)"
            return "PID \(process.pid) of \(user)"
        }
        return shown.joined(separator: ", ") + (processes.count > 3 ? " and \(processes.count - 3) more" : "")
    }

    // MARK: Helpers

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
            printOutput("pmset: \(Self.english(error))")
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

    /// What macOS says about an error, always in English like the rest of the pane. `localizedDescription` is in the
    /// app's language. These are the two kinds of errors that `Process` and the process list give.
    static func english(_ error: Error) -> String {
        if let error = error as? CocoaError, error.code == .fileNoSuchFile, let path = error.filePath {
            return "The file “\(URL(filePath: path).lastPathComponent)” doesn’t exist."
        }
        if let error = error as? POSIXError {
            return "The operation couldn’t be completed. \(String(cString: strerror(error.code.rawValue)))"
        }
        return error.localizedDescription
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
