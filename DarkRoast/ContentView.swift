import SwiftUI

struct ContentView: View {
    @Bindable var brew: Brew
    let power: PowerSource
    /// Tests pass their own, so they never touch the user's clipboard.
    var pasteboard = NSPasteboard.general
    /// A light tap in the trackpad.
    var haptic = { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
    /// Tests listen here instead of VoiceOver.
    var announce = FeedbackLine.announceToVoiceOver
    /// Start and Stop share the first one, Restart and Display off the second. They are kept here because this view stays.
    @State var mainLook = PressLook()
    @State var secondLook = PressLook()
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isTypingHours: Bool
    private enum RunButton { case start, stop, restart, displayOff }
    /// Set only by the keyboard: a click doesn't give a button the focus.
    @FocusState private var focusedButton: RunButton?

    private var theme: Theme { .of(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            tiles
            VStack(alignment: .leading, spacing: 8) {
                SegmentedRow(
                    name: String(localized: "Display"), options: [
                        (.offNow, String(localized: "Off now"), .offNow), (.keepOn, String(localized: "Keep on"), .keepOn),
                        (.auto, String(localized: "Auto"), .auto),
                    ],
                    selection: $brew.settings.display, theme: theme) {}
                SegmentedRow(
                    name: String(localized: "Time"), options: [
                        (.none, String(localized: "No limit"), .noLimit), (.oneHour, String(localized: "1 h"), .oneHour),
                        (.fiveHours, String(localized: "5 h"), .fiveHours),
                    ],
                    selection: preset, isLastInUse: isTypingHours, theme: theme
                ) {
                    HoursField(
                        hours: brew.typedHours, isSelected: isCustomLimit, isFocused: $isTypingHours, theme: theme,
                        onType: brew.typeHours)
                }
                hint
            }
            actions
            VStack(spacing: 4) {
                TerminalPane(log: brew.log, nextCommand: brew.nextCommand, copyText: brew.commandToCopy, theme: theme, pasteboard: pasteboard)
                FeedbackLine(theme: theme, pasteboard: pasteboard, announce: announce)
            }
        }
        .padding(EdgeInsets(top: 6, leading: 16, bottom: 16, trailing: 16))
        .frame(width: 340)
        .font(.system(size: 13))
        .foregroundStyle(theme.text)
        .movesWindow()
        .showsHintCards()
        .background(theme.background)
        // The title bar gets the same color as the content.
        .toolbarBackground(theme.background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
    }

    private var header: some View {
        HStack(spacing: 12) {
            MugView(isHot: brew.isRunning, steam: theme.steam)
            VStack(alignment: .leading, spacing: 1) {
                (brew.isRunning ? Text("Wide awake") : Text("Ready to brew"))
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
            RunSummary(run: run)
        } else {
            Text("Your Mac can sleep as usual")
        }
    }

    private var tiles: some View {
        HStack(spacing: 8) {
            FlagTile(
                flag: "-i", label: String(localized: "Idle sleep"), hint: .idleSleep,
                voiceOverHint: "Prevent the system from idle sleeping",
                isOn: $brew.settings.idleSleep, theme: theme)
            FlagTile(
                flag: "-m", label: String(localized: "Disk sleep"), hint: .diskSleep,
                voiceOverHint: "Prevent the disk from idle sleeping",
                isOn: $brew.settings.diskSleep, theme: theme)
            FlagTile(
                flag: "-s", label: String(localized: "Sleep on AC"), hint: .systemSleep,
                voiceOverHint: "Prevent system sleep. Works only on AC power",
                isOn: $brew.settings.systemSleep, theme: theme)
        }
    }

    /// Picking a preset ends typing. The mouse does that anyway, VoiceOver doesn't.
    private var preset: Binding<TimeLimit> {
        Binding { brew.settings.limit } set: {
            isTypingHours = false
            brew.settings.limit = $0
        }
    }

    private var isCustomLimit: Bool {
        if case .custom = brew.settings.limit { true } else { false }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(brew.settings.hint(
                onBattery: power.isOnBattery, isRunning: brew.isRunning, needsRestart: brew.needsRestart,
                isTypingHours: isTypingHours))
            if Lid.exists {
                // One text of two parts, so VoiceOver reads it as one.
                (Text("For here, not to go.").foregroundStyle(brew.isRunning ? theme.text : theme.muted)
                    + Text(verbatim: " ") + Text("Keep the lid open.").fontWeight(.semibold).foregroundStyle(theme.text))
                    .hintCard(.lid)
                    .accessibilityHint("Closing it usually puts your Mac to sleep")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(theme.muted)
        // Room for two lines, so the window has the same height on Macs without a lid.
        .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
    }

    /// The buttons, or the card in their place. What drops the second click of a double click stays the same view
    /// for both, so a double click on Kill all can't press a button of the card.
    private var actions: some View {
        VStack(spacing: 0) {
            if let processes = brew.killAllWarning {
                KillAllCard(
                    processes: processes, listChanged: brew.killAllListChanged, theme: theme,
                    cancel: brew.cancelKillAll, confirm: brew.confirmKillAll)
                    // Closing the window with the card open is a Cancel too.
                    .onDisappear { brew.cancelKillAll() }
            } else {
                buttons
            }
        }
        .background(SingleClicksOnly())
        .background(SinglePressesOnly())
    }

    /// Start and Stop are never there together, and neither are the two that can follow Stop.
    private var mainRunButton: RunButton { brew.isRunning ? .stop : .start }
    private var secondRunButton: RunButton? {
        if brew.needsRestart { return .restart }
        return brew.isRunning && brew.settings.display == .offNow ? .displayOff : nil
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            // Two buttons, not one that changes: then a press that began on Stop can't end as Start.
            if brew.isRunning {
                mainButton("Stop") { brew.stop(); haptic() }
                    .focused($focusedButton, equals: .stop)
                    .hintCard(.stop)
            } else {
                mainButton("Start") { brew.start(); haptic() }
                    .focused($focusedButton, equals: .start)
                    .hintCard(.start)
            }
            if secondRunButton == .restart {
                secondButton("Restart") { brew.restart() }
                    .focused($focusedButton, equals: .restart)
                    .hintCard(.restart)
            } else if secondRunButton == .displayOff {
                secondButton("Display off") { brew.turnDisplayOff() }
                    .focused($focusedButton, equals: .displayOff)
                    .hintCard(.displayOff)
            }
            Button("Kill all") { brew.killAll() }
                .buttonStyle(BoxButtonStyle(fill: .clear, text: theme.text, border: theme.line, isWide: false))
                .hintCard(.killAll)
                .accessibilityHint("Stops every caffeinate process of yours")
        }
        // When the button with the focus goes away, SwiftUI takes the focus from it. After Restart and Display off it
        // even gives it to Kill all. That happens after `isRunning` has changed, and not always equally late, so the focus moves on
        // only when it has really left the button.
        .onChange(of: focusedButton) { old, new in
            if new == nil, old != mainRunButton, old != secondRunButton { focusedButton = mainRunButton }
        }
    }

    private func mainButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(BoxButtonStyle(
                fill: theme.button, text: theme.buttonText, border: .clear, isWide: true, isBold: true,
                pressed: theme.buttonPressed, look: mainLook))
    }

    private func secondButton(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(BoxButtonStyle(fill: theme.tint, text: theme.text, border: theme.accent, isWide: true, look: secondLook))
    }
}

/// Redraws only this text, once a second, and only while the window is open.
/// `TimelineView` would tick by the wall clock. The time in the text comes from another one, and as they drift apart,
/// some seconds would be shown twice or not at all.
private struct RunSummary: View {
    let run: Brew.Run
    @State private var now = SuspendingClock.now

    var body: some View {
        Text(run.summary(at: now))
            .task(id: run.id) {
                now = .now
                while !Task.isCancelled {
                    try? await Task.sleep(until: run.nextSecond(after: .now), clock: .suspending)
                    now = .now
                }
            }
    }
}
