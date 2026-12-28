extension CaffeinateSettings {
    /// The line under the controls. The first condition that matches wins, so the order matters.
    /// Everything it depends on is passed in, so every case can be tested on any Mac.
    func hint(onBattery: Bool, isRunning: Bool, needsRestart: Bool, isTypingHours: Bool) -> String {
        if needsRestart {
            return "Settings changed. Restart to apply them."
        }
        if isTypingHours {
            return "Type 1 to 99 hours. Then your Mac can sleep again."
        }
        if !idleSleep && !diskSleep && !systemSleep && display != .keepOn {
            return "With no flags, caffeinate works the same as -i."
        }
        if onBattery && systemSleep {
            return "On battery, -s has no effect. It needs AC power."
        }
        switch display {
        case .offNow where isRunning: return "The display can sleep, your Mac stays awake."
        case .offNow: return "Display turns off on Start and may lock your Mac."
        case .keepOn: return "Keeps the display on. Adds the -d flag."
        case .auto: return "The display sleeps on its usual schedule."
        }
    }
}
