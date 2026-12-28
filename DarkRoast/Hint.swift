import Foundation

extension CaffeinateSettings {
    /// The line under the controls. The first condition that matches wins, so the order matters.
    /// Everything it depends on is passed in, so every case can be tested on any Mac.
    func hint(onBattery: Bool, isRunning: Bool, needsRestart: Bool, isTypingHours: Bool) -> String {
        if needsRestart {
            return String(localized: "Settings changed. Restart to apply them.")
        }
        if isTypingHours {
            return String(localized: "Type 1 to 99 hours. Then your Mac can sleep again.")
        }
        if !idleSleep && !diskSleep && !systemSleep && display != .keepOn {
            return String(localized: "With no flags, caffeinate works the same as -i.")
        }
        if onBattery && systemSleep {
            return String(localized: "On battery, -s has no effect. It needs AC power.")
        }
        switch display {
        case .offNow where isRunning: return String(localized: "The display can sleep. The brew goes on.")
        case .offNow: return String(localized: "Display turns off on Start and may lock your Mac.")
        case .keepOn: return String(localized: "Keeps the display on. Adds the -d flag.")
        case .auto: return String(localized: "The display sleeps on its usual schedule.")
        }
    }
}
