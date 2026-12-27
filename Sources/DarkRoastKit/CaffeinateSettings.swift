import Foundation

/// What happens to the display. `-d` keeps it on and `pmset displaysleepnow` turns it off,
/// so they are one choice and can never be combined.
enum DisplayMode: CaseIterable {
    case offNow, keepOn, auto
}

/// The user's choices, and the exact commands they turn into.
struct CaffeinateSettings: Equatable {
    var idleSleep = true
    var diskSleep = true
    var systemSleep = true
    var display = DisplayMode.offNow
    /// 0 means no limit.
    var hours = 0

    var hasNoFlags: Bool {
        !idleSleep && !diskSleep && !systemSleep && display != .keepOn
    }

    var timeLimit: TimeInterval? {
        hours > 0 ? TimeInterval(hours * 3600) : nil
    }

    var arguments: [String] {
        let flags = (display == .keepOn ? "d" : "")
            + (idleSleep ? "i" : "")
            + (diskSleep ? "m" : "")
            + (systemSleep ? "s" : "")
        return (flags.isEmpty ? [] : ["-" + flags])
            + (hours > 0 ? ["-t", String(hours * 3600)] : [])
    }

    var caffeinateCommand: String {
        (["caffeinate"] + arguments).joined(separator: " ")
    }

    /// The line you would type in Terminal to get the same result.
    var fullCommand: String {
        caffeinateCommand + " &" + (display == .offNow ? " pmset displaysleepnow" : "")
    }
}
