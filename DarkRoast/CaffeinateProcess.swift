import Foundation

/// A running `caffeinate`, or a program that `killall caffeinate` would take for one.
struct CaffeinateProcess: Equatable, Sendable {
    /// macOS reuses PIDs, so the start time belongs to it.
    struct ID: Hashable {
        let pid: Int32
        let startedAt: Int
    }

    let pid: Int32
    let parentPID: Int32
    /// The real user ID, which `killall` goes by.
    let userID: uid_t
    /// The program file. Nil if macOS doesn't tell. Any file can be named `caffeinate`, so the folder counts too.
    let path: String?
    /// The first one is the name it was started under. Nil when macOS doesn't tell, as for other users' processes.
    let arguments: [String]?
    /// In microseconds.
    let startedAt: Int

    var id: ID { ID(pid: pid, startedAt: startedAt) }

    var isCaffeinate: Bool { path == "/usr/bin/caffeinate" }

    /// Whether `killall caffeinate` ends it. `killall` looks only at this user's processes, and not at the file
    /// but at the name a process was started under, without the folder. That name can be anything.
    /// If it can't be read, the answer is yes, unless the file is known to be another program.
    var isMatchedByKillall: Bool {
        guard userID == getuid() else { return false }
        guard let startedAs = arguments?.first else { return path == nil || isCaffeinate }
        return startedAs.split(separator: "/", omittingEmptySubsequences: false).last == "caffeinate"
    }

    /// The command on one line, without the folder. Only for showing.
    var commandLine: String {
        (["caffeinate"] + (arguments ?? []).dropFirst()).joined(separator: " ")
            .split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}

extension CaffeinateProcess {
    /// Asks macOS for the list, the same way `ps` and `killall` do. Changes nothing.
    static func running() throws -> [CaffeinateProcess] {
        var buffer = [UInt8](repeating: 0, count: try longestArguments())
        return try allProcesses().compactMap { info in
            // A zombie has already ended. It only waits for its parent to notice.
            guard info.kp_proc.p_stat != SZOMB else { return nil }
            let started = info.kp_proc.p_un.__p_starttime
            let userID = info.kp_eproc.e_pcred.p_ruid
            let pid = info.kp_proc.p_pid
            let path = path(of: pid)
            let arguments = userID == getuid() ? arguments(of: pid, buffer: &buffer) : nil
            // It may have ended since the list was made. Then there is nothing to read.
            if path == nil || arguments == nil, kill(pid, 0) != 0, errno == ESRCH { return nil }
            let process = CaffeinateProcess(
                pid: pid, parentPID: info.kp_eproc.e_ppid, userID: userID, path: path, arguments: arguments,
                startedAt: Int(started.tv_sec) * 1_000_000 + Int(started.tv_usec))
            return process.isCaffeinate || process.isMatchedByKillall ? process : nil
        }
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
