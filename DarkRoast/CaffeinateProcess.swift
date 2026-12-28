import Foundation

/// A running `caffeinate`, of any user.
struct CaffeinateProcess: Equatable, Sendable {
    /// macOS reuses PIDs, so the start time belongs to it.
    struct ID: Hashable {
        let pid: Int32
        let startedAt: Int
    }

    /// What came of the attempt to end a process.
    enum Signal: Equatable {
        case sent
        /// It had ended before, so nothing was sent.
        case gone
        /// With the error number of `kill`.
        case failed(Int32)
    }

    /// Any file can be named `caffeinate`, so the folder counts too.
    static let program = "/usr/bin/caffeinate"

    let pid: Int32
    let parentPID: Int32
    /// The real user ID: who started it.
    let userID: uid_t
    /// The first one is the name it was started under. Nil when macOS doesn't tell, as for other users' processes.
    let arguments: [String]?
    /// In microseconds.
    let startedAt: Int

    var id: ID { ID(pid: pid, startedAt: startedAt) }

    var isMine: Bool { userID == getuid() }

    /// The command on one line, without the folder. Only for showing.
    var commandLine: String {
        (["caffeinate"] + (arguments ?? []).dropFirst()).joined(separator: " ")
            .split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    /// Asks the process to end, like `kill` in Terminal. Looks once more right before, because another program
    /// may have got the PID by now. It can still ignore the signal, so `sent` doesn't mean that it is gone.
    func terminate() -> Signal {
        // 0 and below mean whole groups of processes, and 1 starts all the others.
        guard pid > 1, pid != getpid() else { return .failed(EINVAL) }
        guard Self.startTime(of: pid) == startedAt, Self.path(of: pid) == Self.program else { return .gone }
        if kill(pid, SIGTERM) == 0 { return .sent }
        return errno == ESRCH ? .gone : .failed(errno)
    }
}

extension CaffeinateProcess {
    /// Asks macOS for the list, the same way `ps` does. Changes nothing.
    static func running() throws -> [CaffeinateProcess] {
        var buffer = [UInt8](repeating: 0, count: try longestArguments())
        return try allProcesses().compactMap { info in
            let pid = info.kp_proc.p_pid
            guard let startedAt = startTime(info), path(of: pid) == program else { return nil }
            let userID = info.kp_eproc.e_pcred.p_ruid
            return CaffeinateProcess(
                pid: pid, parentPID: info.kp_eproc.e_ppid, userID: userID,
                arguments: userID == getuid() ? arguments(of: pid, buffer: &buffer) : nil, startedAt: startedAt)
        }
    }

    private static func startTime(of pid: Int32) -> Int? {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        // Without such a process the call succeeds and returns nothing.
        guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return startTime(info)
    }

    /// Nil for a zombie: it has already ended and only waits for its parent to notice.
    private static func startTime(_ info: kinfo_proc) -> Int? {
        guard info.kp_proc.p_stat != SZOMB else { return nil }
        let time = info.kp_proc.p_un.__p_starttime
        return Int(time.tv_sec) * 1_000_000 + Int(time.tv_usec)
    }

    private static func allProcesses() throws -> [kinfo_proc] {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        // The list can grow between the two calls. Then the second one fails, and it starts over.
        for _ in 0..<5 {
            var size = 0
            guard sysctl(&query, 3, nil, &size, nil, 0) == 0 else { break }
            var list = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 50)
            size = list.count * MemoryLayout<kinfo_proc>.stride
            if sysctl(&query, 3, &list, &size, nil, 0) == 0 {
                // Never really empty: this app is in it.
                guard size > 0 else { throw POSIXError(.EIO) }
                return Array(list.prefix(size / MemoryLayout<kinfo_proc>.stride))
            }
            guard errno == ENOMEM else { break }
        }
        throw currentError()
    }

    private static func longestArguments() throws -> Int {
        var query = [CTL_KERN, KERN_ARGMAX]
        var result: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctl(&query, 2, &result, &size, nil, 0) == 0 else { throw currentError() }
        return Int(result) + MemoryLayout<Int32>.size
    }

    private static func currentError() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    /// Works for other users' processes too, without admin rights.
    private static func path(of pid: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }

    /// macOS returns the number of arguments, the path of the program, a few zeros,
    /// and then the arguments with a zero after each.
    private static func arguments(of pid: Int32, buffer: inout [UInt8]) -> [String]? {
        var query = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = buffer.count
        let countSize = MemoryLayout<Int32>.size
        guard sysctl(&query, 3, &buffer, &size, nil, 0) == 0, size > countSize else { return nil }
        let count = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
        var rest = buffer[countSize..<size].drop { $0 != 0 }.drop { $0 == 0 }
        var result: [String] = []
        for _ in 0..<count where !rest.isEmpty {
            let argument = rest.prefix { $0 != 0 }
            result.append(String(decoding: argument, as: UTF8.self))
            rest = rest.dropFirst(argument.count + 1)
        }
        return result.isEmpty ? nil : result
    }
}
