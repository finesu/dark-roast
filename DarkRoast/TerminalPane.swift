import AppKit
import SwiftUI

/// The small terminal at the bottom. It shows what has run and the command the next click runs, and copies the command.
struct TerminalPane: View {
    let log: [Brew.Line]
    /// Empty while it runs: then only the cursor waits after the `$`.
    let nextCommand: String
    /// The command for the current choices, also while it runs. It has no `-w`.
    let copyText: String
    let theme: Theme
    let pasteboard: NSPasteboard
    @State private var isOpen = true
    @State private var showsCopied = false
    /// Hides "Copied" after 1.6 seconds, also while the window is closed.
    @State private var hidingCopied: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            header
            if isOpen { output }
        }
        .background { RoundedRectangle(cornerRadius: 10).fill(theme.terminal).allowsHitTesting(false) }
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line, lineWidth: 0.5).allowsHitTesting(false) }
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
            .cursor(.pointingHand)
            .accessibilityLabel("Terminal")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            Spacer()
            Button(action: copy) {
                Text(showsCopied ? "Copied" : "Copy command").headerButton()
            }
            .cursor(.pointingHand)
            .help("Copies the command without -w, which ties it to this app")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(Theme.terminalHeader)
        .padding(.horizontal, 4)
    }

    private var output: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(log) { line in
                    Text(line.text)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(line.isCommand ? Theme.ivory : Theme.terminalHeader)
                        .lineSpacing(4)
                        .padding(.bottom, 4)
                        .allowsHitTesting(false)
                }
                CommandText(command: nextCommand)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            // Short output starts at the top, although the pane scrolls to the bottom.
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .background(WindowDrag())
        }
        .defaultScrollAnchor(.bottom)
        .frame(height: 92)
    }

    private func copy() {
        pasteboard.clearContents()
        pasteboard.setString(copyText, forType: .string)
        showsCopied = true
        hidingCopied?.cancel()
        hidingCopied = Task {
            // Throws when another click cancels this task, and then the newer one hides "Copied".
            guard (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
            showsCopied = false
        }
    }
}

private extension View {
    /// Makes the whole 30-point strip around a header label clickable.
    func headerButton() -> some View {
        padding(.horizontal, 8).frame(height: 30).contentShape(.rect)
    }
}
