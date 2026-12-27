/// What happens to the display. `-d` keeps it on and `pmset displaysleepnow` turns it off,
/// so they are one choice and can never be combined.
enum DisplayMode: CaseIterable {
    case offNow, keepOn, auto
}

/// How long `caffeinate` runs. The raw value is what `-t` expects: seconds.
enum TimeLimit: Int, CaseIterable {
    case none = 0
    case oneHour = 3600
    case fiveHours = 18000
    case eightHours = 28800
}

/// The user's choices, and the exact command they turn into. Runs nothing.
struct CaffeinateSettings: Equatable {
    var idleSleep = true
    var diskSleep = true
    var systemSleep = true
    var display = DisplayMode.offNow
    var limit = TimeLimit.none
    /// `caffeinate` ends together with this process. Not a choice of the user: `Brew` sets it for what it runs.
    var watchedPID: Int32?

    /// Arguments for `caffeinate`, one per element. A process is launched from this array,
    /// never from the text below, so no shell has to parse it.
    var arguments: [String] {
        var flags = ""
        if display == .keepOn { flags += "d" }
        if idleSleep { flags += "i" }
        if diskSleep { flags += "m" }
        if systemSleep { flags += "s" }

        var result: [String] = []
        if !flags.isEmpty { result.append("-" + flags) }
        if limit != .none { result += ["-t", String(limit.rawValue)] }
        if let watchedPID { result += ["-w", String(watchedPID)] }
        return result
    }

    /// The `caffeinate` part alone. Only for showing.
    var caffeinateLine: String { (["caffeinate"] + arguments).joined(separator: " ") }

    /// The line you would type in Terminal to get the same result. Only for showing and copying.
    var shellLine: String {
        let command = caffeinateLine + " &"
        return display == .offNow ? command + " pmset displaysleepnow" : command
    }
}
