extension CaffeinateSettings {
    /// The line under the controls. The first condition that matches wins, so the order matters.
    /// The power source is passed in, so every case can be tested on any Mac.
    func hint(onBattery: Bool) -> String {
        if !idleSleep && !diskSleep && !systemSleep && display != .keepOn {
            return "With no flags, caffeinate works the same as -i."
        }
        if onBattery && systemSleep {
            return "On battery, -s has no effect. It works only on AC power."
        }
        switch display {
        case .offNow: return "Turns the display off on Start. The Mac locks if Lock Screen settings require a password."
        case .keepOn: return "Keeps the display on. Adds the -d flag."
        case .auto: return "The display sleeps on its usual schedule."
        }
    }
}
