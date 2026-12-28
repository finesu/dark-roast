import SwiftUI

/// Takes the place of the button row when Kill all would also end processes that other apps started.
struct KillAllCard: View {
    let processes: [CaffeinateProcess]
    let listChanged: Bool
    let theme: Theme
    let cancel: () -> Void
    /// Gets the list that this card shows.
    let confirm: ([CaffeinateProcess]) -> Void
    private enum CardButton { case cancel, killAll }
    @FocusState private var focusedButton: CardButton?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title(count: processes.count, listChanged: listChanged))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Self.lines(processes), id: \.self) { line in
                        Text(line).lineLimit(1).truncationMode(.tail)
                    }
                }
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(theme.muted)
            }
            HStack(spacing: 8) {
                Button("Cancel", action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .focused($focusedButton, equals: .cancel)
                    .buttonStyle(BoxButtonStyle(fill: .clear, text: theme.text, border: theme.line, isWide: true, height: 34))
                Button("Kill all") { confirm(processes) }
                    .buttonStyle(BoxButtonStyle(
                        fill: Theme.danger, text: .white, border: .clear, isWide: true, isBold: true, height: 34))
                    .focused($focusedButton, equals: .killAll)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.card, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Confirm Kill all")
        // The red button was pressed for the old list. With the focus still on it, one more Space would confirm
        // the new one before anyone could read it.
        .onChange(of: processes) {
            if focusedButton == .killAll { focusedButton = .cancel }
        }
    }

    /// One process has a sentence of its own. The catalog can't do that: in Ukrainian its "one" is also 21 and 31.
    static func title(count: Int, listChanged: Bool) -> String {
        if listChanged {
            return count == 1
                ? String(localized: "The list has changed, so nothing was stopped. It now has a process that another app started:")
                : String(localized: "The list has changed, so nothing was stopped. It now has \(count) processes that other apps started:")
        }
        return count == 1
            ? String(localized: "This also stops a process that another app started, possibly Claude Code:")
            : String(localized: "This also stops \(count) processes that other apps started, possibly Claude Code:")
    }

    /// At most three processes, so the card stays small.
    static func lines(_ processes: [CaffeinateProcess]) -> [String] {
        let shown = processes.prefix(3).map { "\($0.pid) \($0.commandLine)" }
        return processes.count > 3 ? shown + [String(localized: "and \(processes.count - 3) more")] : shown
    }
}
