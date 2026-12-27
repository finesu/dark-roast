import AppKit
import SwiftUI

struct ContentView: View {
    @Bindable var model: BrewModel
    @State var terminalOpen = true
    @Environment(\.colorScheme) private var colorScheme

    private var theme: Theme { .of(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusHeader(model: model, theme: theme)
            flags
            VStack(alignment: .leading, spacing: 8) {
                SegmentedRow(name: "Display", options: [(.offNow, "Off now"), (.keepOn, "Keep on"), (.auto, "Auto")],
                             selection: $model.settings.display, theme: theme)
                SegmentedRow(name: "Time", options: [(0, "No limit"), (1, "1 h"), (4, "4 h"), (8, "8 h")],
                             selection: $model.settings.hours, theme: theme)
                Text(model.hint)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    // Room for two lines, so the window doesn't jump when the hint changes.
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
            }
            if model.othersToConfirm.isEmpty {
                actions
            } else {
                killAllQuestion
            }
            TerminalPane(model: model, theme: theme, isOpen: $terminalOpen)
        }
        .padding(EdgeInsets(top: 6, leading: 16, bottom: 16, trailing: 16))
        .frame(width: 340)
        .font(.system(size: 13))
        .foregroundStyle(theme.text)
        .background(theme.background)
    }

    private var flags: some View {
        HStack(spacing: 8) {
            FlagTile(flag: "-i", label: "Idle sleep", help: "Prevent the system from idle sleeping",
                     isOn: $model.settings.idleSleep, theme: theme)
            FlagTile(flag: "-m", label: "Disk sleep", help: "Prevent the disk from idle sleeping",
                     isOn: $model.settings.diskSleep, theme: theme)
            FlagTile(flag: "-s", label: "Sleep on AC", help: "Prevent system sleep. Works only on AC power",
                     isOn: $model.settings.systemSleep, theme: theme)
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(model.isRunning ? "Stop" : "Start") {
                if model.isRunning { model.stop() } else { model.start() }
            }
            .buttonStyle(BoxButtonStyle(fill: theme.button, text: theme.buttonText, isBold: true))

            if model.needsRestart {
                Button("Restart") { model.restart() }
                    .buttonStyle(BoxButtonStyle(fill: theme.tint, text: theme.text, border: theme.accent))
            } else if model.isRunning && model.settings.display == .offNow {
                Button("Display off") { Task { await model.turnDisplayOff() } }
                    .buttonStyle(BoxButtonStyle(fill: theme.tint, text: theme.text, border: theme.accent))
            }

            Button("Kill all") { Task { await model.requestKillAll() } }
                .buttonStyle(BoxButtonStyle(text: theme.text, border: theme.border, isWide: false))
                .help("killall caffeinate")
        }
    }

    private var killAllQuestion: some View {
        let others = model.othersToConfirm
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(others.count == 1
                    ? "This also stops a process that another app started, possibly Claude Code:"
                    : "This also stops \(others.count) processes that other apps started, possibly Claude Code:")
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(others.prefix(4)) { process in
                    Text(verbatim: "\(process.pid) \(process.command)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(2)
                }
                if others.count > 4 {
                    Text("and \(others.count - 4) more").font(.system(size: 12)).foregroundStyle(theme.muted)
                }
            }
            HStack(spacing: 8) {
                Button("Cancel") { model.cancelKillAll() }
                    .buttonStyle(BoxButtonStyle(text: theme.text, border: theme.border))
                    .keyboardShortcut(.cancelAction)
                Button("Kill all") { Task { await model.killAll() } }
                    .buttonStyle(BoxButtonStyle(fill: Theme.danger, text: .white, isBold: true))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.card, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border) }
    }
}

private struct StatusHeader: View {
    let model: BrewModel
    let theme: Theme

    var body: some View {
        HStack(spacing: 12) {
            MugView(isHot: model.isRunning, steam: theme.steam)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.isRunning ? "Wide awake" : "Ready to brew")
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                if let run = model.run {
                    TimelineView(.periodic(from: run.startedAt, by: 1)) { context in
                        Text(verbatim: runDescription(run, at: context.date))
                    }
                    .monospacedDigit()
                    .foregroundStyle(theme.muted)
                } else {
                    Text("Your Mac can sleep as usual").foregroundStyle(theme.muted)
                }
            }
        }
    }
}

func runDescription(_ run: BrewModel.Run, at date: Date) -> String {
    let elapsed = max(0, date.timeIntervalSince(run.startedAt))
    guard let limit = run.settings.timeLimit else { return "\(clock(elapsed)) · PID \(run.pid)" }
    return "\(clock(min(elapsed, limit))) of \(clock(limit)) · PID \(run.pid)"
}

func clock(_ interval: TimeInterval) -> String {
    let seconds = Int(interval)
    let minutesAndSeconds = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
    return seconds >= 3600 ? "\(seconds / 3600):\(minutesAndSeconds)" : minutesAndSeconds
}

private struct FlagTile: View {
    let flag: String
    let label: String
    let help: String
    @Binding var isOn: Bool
    let theme: Theme

    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(flag).font(.system(size: 15, weight: .semibold, design: .monospaced))
                    Spacer()
                    Circle()
                        .strokeBorder(isOn ? theme.accent : theme.off, lineWidth: isOn ? 4 : 1.5)
                        .frame(width: 14, height: 14)
                }
                Text(label).font(.system(size: 12)).foregroundStyle(theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(isOn ? theme.tint : .clear, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isOn ? theme.accent : theme.border) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel("\(flag), \(label)")
        .accessibilityHint(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct SegmentedRow<Value: Hashable>: View {
    let name: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    let theme: Theme

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
                .frame(width: 50, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(options, id: \.value) { option in
                    let isOn = selection == option.value
                    Button { selection = option.value } label: {
                        Text(option.label)
                            .font(.system(size: 12))
                            .foregroundStyle(isOn ? theme.text : theme.muted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background {
                                if isOn {
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(theme.selected)
                                        .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                                }
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(name): \(option.label)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(2)
            .background(theme.track, in: .rect(cornerRadius: 9))
        }
    }
}

private struct BoxButtonStyle: ButtonStyle {
    var fill = Color.clear
    let text: Color
    var border = Color.clear
    var isBold = false
    var isWide = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: isBold ? .semibold : .regular))
            .foregroundStyle(text)
            .lineLimit(1)
            .padding(.horizontal, isWide ? 0 : 14)
            .frame(maxWidth: isWide ? .infinity : nil)
            .frame(height: 36)
            .background(fill, in: .rect(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(border) }
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct TerminalPane: View {
    let model: BrewModel
    let theme: Theme
    @Binding var isOpen: Bool
    @State private var copied = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { isOpen.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .rotationEffect(.degrees(isOpen ? 0 : -90))
                        Text("Terminal")
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .contentShape(.rect)
                }
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                Spacer()
                Button(action: copy) {
                    Text(copied ? "Copied" : "Copy command")
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .contentShape(.rect)
                }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Theme.terminalText)
            .padding(.horizontal, 4)

            if isOpen { output }
        }
        .background(theme.terminal, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.border, lineWidth: 0.5) }
    }

    private var output: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.log) { line in
                        if line.isCommand {
                            prompt + Text(verbatim: line.text).foregroundStyle(Theme.ivory)
                        } else {
                            Text(verbatim: line.text).foregroundStyle(Theme.terminalText)
                        }
                    }
                    (prompt + Text(verbatim: model.preview).foregroundStyle(Theme.terminalText) + Text("▋").foregroundStyle(Theme.clay))
                        .id("prompt")
                }
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 0, leading: 12, bottom: 10, trailing: 12))
            }
            .frame(height: 92)
            .onAppear { scroll.scrollTo("prompt", anchor: .bottom) }
            .onChange(of: model.log) { scroll.scrollTo("prompt", anchor: .bottom) }
            .onChange(of: model.preview) { scroll.scrollTo("prompt", anchor: .bottom) }
        }
    }

    private var prompt: Text { Text("$ ").foregroundStyle(Theme.clay) }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.settings.fullCommand, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            copied = false
        }
    }
}
