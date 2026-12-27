import SwiftUI

struct ContentView: View {
    @Bindable var brew: Brew
    let power: PowerSource
    @Environment(\.colorScheme) private var colorScheme

    private var theme: Theme { .of(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            tiles
            VStack(alignment: .leading, spacing: 8) {
                SegmentedRow(
                    name: "Display", options: [(.offNow, "Off now"), (.keepOn, "Keep on"), (.auto, "Auto")],
                    selection: $brew.settings.display, theme: theme)
                SegmentedRow(
                    name: "Time", options: [(.none, "No limit"), (.oneHour, "1 h"), (.fiveHours, "5 h"), (.eightHours, "8 h")],
                    selection: $brew.settings.limit, theme: theme)
                hint
            }
            buttons
            TerminalPane(log: brew.log, nextCommand: brew.nextCommand, copyText: brew.settings.shellLine, theme: theme)
        }
        .padding(EdgeInsets(top: 6, leading: 16, bottom: 16, trailing: 16))
        .frame(width: 340)
        .font(.system(size: 13))
        .foregroundStyle(theme.text)
        .background(theme.background)
        // The title bar gets the same color as the content.
        .toolbarBackground(theme.background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
    }

    private var header: some View {
        HStack(spacing: 12) {
            MugView(isHot: brew.isRunning, steam: theme.steam)
            VStack(alignment: .leading, spacing: 1) {
                Text(brew.isRunning ? "Wide awake" : "Ready to brew")
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                summary
                    .foregroundStyle(theme.muted)
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder private var summary: some View {
        if let run = brew.run {
            // Redraws only this text, once a second, and only while the window is open.
            TimelineView(.periodic(from: run.startedAt, by: 1)) { timeline in
                Text(run.summary(at: timeline.date))
            }
        } else {
            Text("Your Mac can sleep as usual")
        }
    }

    private var tiles: some View {
        HStack(spacing: 8) {
            FlagTile(
                flag: "-i", label: "Idle sleep", tooltip: "Prevent the system from idle sleeping",
                isOn: $brew.settings.idleSleep, theme: theme)
            FlagTile(
                flag: "-m", label: "Disk sleep", tooltip: "Prevent the disk from idle sleeping",
                isOn: $brew.settings.diskSleep, theme: theme)
            FlagTile(
                flag: "-s", label: "Sleep on AC", tooltip: "Prevent system sleep. Works only on AC power",
                isOn: $brew.settings.systemSleep, theme: theme)
        }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(brew.settings.hint(
                onBattery: power.isOnBattery, isRunning: brew.isRunning, needsRestart: brew.needsRestart))
            if Lid.exists {
                Text("For here, not to go. Keep the lid open.")
                    .foregroundStyle(brew.isRunning ? theme.text : theme.muted)
                    .help("Closing it usually puts your Mac to sleep")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(theme.muted)
        // Room for two lines, so the window has the same height on Macs without a lid.
        .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button(brew.isRunning ? "Stop" : "Start") {
                onSingleClick { brew.isRunning ? brew.stop() : brew.start() }
            }
            .buttonStyle(BoxButtonStyle(
                fill: theme.button, text: theme.buttonText, border: .clear, isWide: true, isBold: true))
            if brew.needsRestart {
                secondButton("Restart") { brew.restart() }
            } else if brew.isRunning && brew.settings.display == .offNow {
                secondButton("Display off") { brew.turnDisplayOff() }
            }
            // Disabled until the app can do it, so it doesn't pretend to work.
            Button("Kill all") {}
                .buttonStyle(BoxButtonStyle(fill: .clear, text: theme.text, border: theme.line, isWide: false))
                .disabled(true)
                .help("Not available yet")
        }
    }

    private func secondButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label) { onSingleClick(action) }
            .buttonStyle(BoxButtonStyle(fill: theme.tint, text: theme.text, border: theme.accent, isWide: true))
    }

    /// The buttons change under the pointer: the second click of a double click on Start would land on Stop.
    private func onSingleClick(_ action: () -> Void) {
        if NSApp.currentEvent?.isRepeatedClick != true { action() }
    }
}

extension NSEvent {
    /// The second and later clicks of a double or triple click. The speed is the one from System Settings.
    var isRepeatedClick: Bool {
        // Only mouse events have a click count. Asking a key press for it throws.
        (type == .leftMouseUp || type == .leftMouseDown) && clickCount > 1
    }
}
