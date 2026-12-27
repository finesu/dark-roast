/// What happens to the display. `-d` keeps it on and `pmset displaysleepnow` turns it off,
/// so they are one choice and can never be combined.
enum DisplayMode: CaseIterable {
    case offNow, keepOn, auto
}

/// The user's own number of hours, always from 1 to 99.
struct Hours: Hashable {
    let count: Int

    /// Keeps the digits, without zeros in front and two at most. Nil when nothing is left.
    init?(typed text: String) {
        let digits = text.filter { $0.isASCII && $0.isNumber }.drop { $0 == "0" }.prefix(2)
        guard let count = Int(digits) else { return nil }
        self.count = count
    }
}

/// How long `caffeinate` runs.
enum TimeLimit: Hashable {
    case none, oneHour, fiveHours
    case custom(Hours)

    /// What `-t` expects. 0 is no limit.
    var seconds: Int {
        switch self {
        case .none: 0
        case .oneHour: 3600
        case .fiveHours: 5 * 3600
        case .custom(let hours): hours.count * 3600
        }
    }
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
        if limit != .none { result += ["-t", String(limit.seconds)] }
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
