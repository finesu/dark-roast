import Foundation

/// What the hint card says about each control. VoiceOver has its own, shorter texts.
enum ControlHint: CaseIterable {
    case idleSleep, diskSleep, systemSleep
    case offNow, keepOn, auto
    case noLimit, oneHour, fiveHours, hours
    case lid
    case start, stop, restart, displayOff, killAll
    case copyCommand
    case feedback

    var title: String { texts.title }
    var text: String { texts.text }

    private var texts: (title: String, text: String) {
        switch self {
        case .idleSleep:
            (String(localized: "Stay awake when idle"),
             String(localized: "Your Mac won’t fall asleep just because nobody touches it. Usually this one is enough."))
        case .diskSleep:
            (String(localized: "Keep disks awake"),
             String(localized: "Idle disks won’t go to sleep. Useful with external hard drives."))
        case .systemSleep:
            (String(localized: "Stay awake on power"),
             String(localized: "Stronger than -i, but works only while plugged in. On battery it does nothing."))
        case .offNow:
            (String(localized: "Lights out, coffee on"),
             String(localized: "Start turns the display off right away. That may lock your Mac."))
        case .keepOn:
            (String(localized: "Screen stays on"),
             String(localized: "The display won’t go to sleep while caffeinate runs."))
        case .auto:
            (String(localized: "Leave the screen to macOS"),
             String(localized: "It turns off on its usual schedule. No barista needed."))
        case .noLimit:
            (String(localized: "Until you stop it"),
             String(localized: "Runs until you press Stop or quit Dark Roast."))
        case .oneHour:
            (String(localized: "One hour, then done"),
             String(localized: "After that your Mac can sleep as usual."))
        case .fiveHours:
            (String(localized: "Five hours, then done"),
             String(localized: "After that your Mac can sleep as usual."))
        case .hours:
            (String(localized: "Your own number"),
             String(localized: "Type whole hours, from 1 to 99."))
        case .lid:
            (String(localized: "Why keep it open?"),
             String(localized: "Closing the lid usually puts your Mac to sleep."))
        case .start:
            (String(localized: "Run the command below"),
             String(localized: "Closing the window won’t stop it. Quitting the app will."))
        case .stop:
            (String(localized: "Stop only this one"),
             String(localized: "Other apps’ caffeinate keeps running."))
        case .restart:
            (String(localized: "Apply the new choices"),
             String(localized: "Stops and starts again. The time starts over too."))
        case .displayOff:
            (String(localized: "Screen off again"),
             String(localized: "Turns the display off now. The brew goes on."))
        case .killAll:
            (String(localized: "Stop every caffeinate"),
             String(localized: "Yours and other apps’. If there are others, it asks first."))
        case .copyCommand:
            (String(localized: "Take it to Terminal"),
             String(localized: "Copies the command without -w, which ties it to this app."))
        case .feedback:
            (String(localized: "Feedback and bugs"),
             String(localized: "Click to copy the address. No mail app will pop up."))
        }
    }
}
