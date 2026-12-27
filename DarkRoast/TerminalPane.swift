import AppKit
import SwiftUI

/// The small terminal at the bottom. It shows the command and copies it.
struct TerminalPane: View {
    let command: String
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
            Text("\(prompt)\(commandText)\(cursor)")
                .font(.system(size: 11.5, design: .monospaced))
                .lineSpacing(4)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
                .accessibilityLabel(command)
        }
        .frame(height: 92)
    }

    private var prompt: Text { Text(verbatim: "$ ").foregroundStyle(Theme.clay) }
    private var commandText: Text { Text(verbatim: command).foregroundStyle(Theme.terminalCommand) }

    /// A 7 × 13 block after a gap of 2. It is an image inside the text, so it wraps with the command.
    private var cursor: Text {
        let block = Image(size: CGSize(width: 9, height: 13)) { context in
            context.fill(Path(CGRect(x: 2, y: 0, width: 7, height: 13)), with: .color(Theme.clay))
        }
        return Text(block).baselineOffset(-2)
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        copies += 1
    }
}

private extension View {
    /// Makes the whole 30-point strip around a header label clickable.
    func headerButton() -> some View {
        padding(.horizontal, 8).frame(height: 30).contentShape(.rect)
    }
}
