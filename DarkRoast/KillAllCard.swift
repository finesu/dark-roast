import SwiftUI

/// Takes the place of the button row when Kill all would also end processes that other apps started.
struct KillAllCard: View {
    let processes: [CaffeinateProcess]
    let theme: Theme
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title(count: processes.count))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Self.lines(processes), id: \.self) { line in
                        Text(line).lineLimit(1).truncationMode(.tail)
                    }
                }
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(theme.muted)
            }
            .allowsHitTesting(false)
            HStack(spacing: 8) {
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(BoxButtonStyle(fill: .clear, text: theme.text, border: theme.line, isWide: true, height: 34))
                Button("Kill all", action: confirm)
                    .buttonStyle(BoxButtonStyle(
                        fill: Theme.danger, text: .white, border: .clear, isWide: true, isBold: true, height: 34))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 10).fill(theme.card).allowsHitTesting(false) }
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Confirm Kill all")
    }

    static func title(count: Int) -> String {
        count == 1
            ? "This also stops a process that another app started, possibly Claude Code:"
            : "This also stops \(count) processes that other apps started, possibly Claude Code:"
    }

    /// At most three processes, so the card stays small.
    static func lines(_ processes: [CaffeinateProcess]) -> [String] {
        let shown = processes.prefix(3).map { "\($0.pid) \($0.commandLine)" }
        return processes.count > 3 ? shown + ["and \(processes.count - 3) more"] : shown
    }
}
