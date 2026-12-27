import AppKit
import SwiftUI

/// The small terminal at the bottom. It shows what has run and the command the next click runs, and copies the command.
struct TerminalPane: View {
    let log: [Brew.Line]
    /// Empty while it runs: then only the cursor waits after the `$`.
    let nextCommand: String
    /// Always the command for the current choices, also while it runs.
    let copyText: String
    let theme: Theme
    @State private var isOpen = true
    /// Counts the clicks on Copy. A new click restarts the 1.6 seconds.
    @State private var copies = 0
    @State private var showsCopied = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if isOpen { output }
        }
        .background(theme.terminal, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line, lineWidth: 0.5) }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                    Text("Terminal")
                }
                .headerButton()
            }
            .accessibilityLabel("Terminal")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            Spacer()
            Button(action: copy) {
                Text(showsCopied ? "Copied" : "Copy command").headerButton()
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Theme.terminalHeader)
        .padding(.horizontal, 4)
        .task(id: copies) {
            guard copies > 0 else { return }
            showsCopied = true
            // Throws when another click restarts this task, and then the newer one hides "Copied".
            guard (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
            showsCopied = false
        }
    }

    private var output: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(log) { line in
                    Text(line.text)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(line.isCommand ? Theme.ivory : Theme.terminalHeader)
                        .lineSpacing(4)
                        .padding(.vertical, 2)
                }
                CommandText(command: nextCommand)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            // Short output starts at the top, although the pane scrolls to the bottom.
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        }
        .defaultScrollAnchor(.bottom)
        .frame(height: 92)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copyText, forType: .string)
        copies += 1
    }
}

private extension View {
    /// Makes the whole 30-point strip around a header label clickable.
    func headerButton() -> some View {
        padding(.horizontal, 8).frame(height: 30).contentShape(.rect)
    }
}
