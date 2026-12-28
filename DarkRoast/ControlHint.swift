/// What the hint card says about each control. VoiceOver has its own, shorter texts.
enum ControlHint: CaseIterable {
    case idleSleep, diskSleep, systemSleep
    case offNow, keepOn, auto
    case noLimit, oneHour, fiveHours, hours
    case lid
    case start, stop, restart, displayOff, killAll
    case copyCommand

    var title: String { texts.title }
    var text: String { texts.text }

    private var texts: (title: String, text: String) {
        switch self {
        case .idleSleep:
            ("Stay awake when idle", "Your Mac won’t fall asleep just because nobody touches it. Usually this one is enough.")
        case .diskSleep:
            ("Keep disks awake", "Idle disks won’t go to sleep. Useful with external hard drives.")
        case .systemSleep:
            ("Stay awake on power", "Stronger than -i, but works only while plugged in. On battery it does nothing.")
        case .offNow:
            ("Screen off, Mac awake", "Start turns the display off right away. That may lock your Mac.")
        case .keepOn:
            ("Screen stays on", "The display won’t go to sleep while caffeinate runs.")
        case .auto:
            ("Leave the screen to macOS", "It turns off on its usual schedule. Your Mac stays awake.")
        case .noLimit:
            ("Until you stop it", "Runs until you press Stop or quit Dark Roast.")
        case .oneHour:
            ("One hour, then done", "After that your Mac can sleep as usual.")
        case .fiveHours:
            ("Five hours, then done", "After that your Mac can sleep as usual.")
        case .hours:
            ("Your own number", "Type whole hours, from 1 to 99.")
        case .lid:
            ("Why keep it open?", "Closing the lid usually puts your Mac to sleep.")
        case .start:
            ("Run the command below", "Closing the window won’t stop it. Quitting the app will.")
        case .stop:
            ("Stop only this one", "Other apps’ caffeinate keeps running.")
        case .restart:
            ("Apply the new choices", "Stops and starts again. The time starts over too.")
        case .displayOff:
            ("Screen off again", "Turns the display off now. Your Mac stays awake.")
        case .killAll:
            ("Stop every caffeinate", "Yours and other apps’. If there are others, it asks first.")
        case .copyCommand:
            ("Take it to Terminal", "Copies the command without -w, which ties it to this app.")
        }
    }
}
