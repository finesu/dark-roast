import Foundation

enum ProcessEnd: Equatable, Sendable {
    /// Exited by itself with this status. With `-t`, 0 means the time ran out.
    case exited(Int32)
    /// Stopped by a signal: our Stop button, `killall`, or someone's `kill`.
    case signalled
}

struct CommandResult: Sendable {
    var status: Int32
    var output: String
}

struct CaffeinateProcess: Identifiable, Equatable, Sendable {
    var pid: Int32
    var command: String
    var id: Int32 { pid }
}

protocol RunningProcess: AnyObject {
    var pid: Int32 { get }
    func terminate()
}

/// Everything the app asks of macOS. Tests replace it with a fake.
protocol SystemShell {
    /// `onExit` may be called on any thread.
    func launchCaffeinate(_ arguments: [String], onExit: @escaping @Sendable (ProcessEnd) -> Void) throws -> RunningProcess
    func run(_ path: String, _ arguments: [String]) async -> CommandResult
}

struct MacShell: SystemShell {
    private final class Child: RunningProcess {
        let process: Process
        init(_ process: Process) { self.process = process }
        var pid: Int32 { process.processIdentifier }
        // Process signals its own child, so this can't hit a stranger that reused the PID.
        func terminate() { if process.isRunning { process.terminate() } }
    }

    func launchCaffeinate(_ arguments: [String], onExit: @escaping @Sendable (ProcessEnd) -> Void) throws -> RunningProcess {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            onExit(finished.terminationReason == .uncaughtSignal ? .signalled : .exited(finished.terminationStatus))
        }
        try process.run()
        return Child(process)
    }

    func run(_ path: String, _ arguments: [String]) async -> CommandResult {
        // Reading the output blocks, so it happens off the main thread to keep the window responsive.
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = pipe
                process.standardError = pipe
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: CommandResult(status: -1, output: error.localizedDescription))
                    return
                }
                // Read before waiting: a full pipe would block the child forever.
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: CommandResult(status: process.terminationStatus, output: output))
            }
        }
    }
}

extension SystemShell {
    /// The current user's caffeinate processes, whoever started them.
    func caffeinateProcesses() async -> [CaffeinateProcess] {
        let result = await run("/bin/ps", ["-x", "-U", String(getuid()), "-o", "pid=,command="])
        return parseCaffeinateProcesses(result.output)
    }
}

func parseCaffeinateProcesses(_ psOutput: String) -> [CaffeinateProcess] {
    psOutput.split(separator: "\n").compactMap { line in
        let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, let pid = Int32(parts[0]) else { return nil }
        var words = parts[1].split(separator: " ").map(String.init)
        // Compare the program itself, so `grep caffeinate` or `sh -c "caffeinate"` don't count.
        guard let program = words.first?.split(separator: "/").last, program == "caffeinate" else { return nil }
        words[0] = "caffeinate"
        return CaffeinateProcess(pid: pid, command: words.joined(separator: " "))
    }
}
