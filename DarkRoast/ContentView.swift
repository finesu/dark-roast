import SwiftUI

struct ContentView: View {
    let power: PowerSource
    @State private var settings = CaffeinateSettings()
    @Environment(\.colorScheme) private var colorScheme

    private var theme: Theme { .of(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            tiles
            VStack(alignment: .leading, spacing: 8) {
                SegmentedRow(
                    name: "Display", options: [(.offNow, "Off now"), (.keepOn, "Keep on"), (.auto, "Auto")],
                    selection: $settings.display, theme: theme)
                SegmentedRow(
                    name: "Time", options: [(.none, "No limit"), (.oneHour, "1 h"), (.fourHours, "4 h"), (.eightHours, "8 h")],
                    selection: $settings.limit, theme: theme)
                hint
            }
            buttons
            TerminalPane(command: settings.shellLine, theme: theme)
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
            MugView()
            VStack(alignment: .leading, spacing: 1) {
                Text("Ready to brew")
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Text("Your Mac can sleep as usual")
                    .foregroundStyle(theme.muted)
            }
        }
    }

    private var tiles: some View {
        HStack(spacing: 8) {
            FlagTile(
                flag: "-i", label: "Idle sleep", tooltip: "Prevent the system from idle sleeping",
                isOn: $settings.idleSleep, theme: theme)
            FlagTile(
                flag: "-m", label: "Disk sleep", tooltip: "Prevent the disk from idle sleeping",
                isOn: $settings.diskSleep, theme: theme)
            FlagTile(
                flag: "-s", label: "Sleep on AC", tooltip: "Prevent system sleep. Works only on AC power",
                isOn: $settings.systemSleep, theme: theme)
        }
    }

    private var hint: some View {
        Text(settings.hint(onBattery: power.isOnBattery))
            .font(.system(size: 12))
            .lineSpacing(2)
            .foregroundStyle(theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            // Room for two lines, so the window doesn't jump when the hint changes.
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
    }

    // Disabled until the app can start and stop caffeinate, so nothing pretends to work.
    private var buttons: some View {
        HStack(spacing: 8) {
            Button("Start") {}
                .buttonStyle(BoxButtonStyle(fill: theme.button, text: theme.buttonText, border: .clear, isWide: true))
            Button("Kill all") {}
                .buttonStyle(BoxButtonStyle(fill: .clear, text: theme.text, border: theme.line, isWide: false))
        }
        .disabled(true)
        .help("Not available yet")
    }
}
