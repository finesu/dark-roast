import SwiftUI

/// The line under the terminal pane. A click copies the address and opens nothing: not everyone uses a mail app.
struct FeedbackLine: View {
    static let address = "darkroast@dubenko.me"
    let theme: Theme
    let pasteboard: NSPasteboard
    /// VoiceOver says this text out loud.
    let announce: (String) -> Void
    @State private var showsCopied = false
    /// Goes back to the address after 1.6 seconds, also while the window is closed.
    @State private var hidingCopied: Task<Void, Never>?

    var body: some View {
        Button(action: copy) {
            // Hidden and not removed, so the place to click stays as wide as it was.
            invitation
                .opacity(showsCopied ? 0 : 1)
                .overlay {
                    if showsCopied { Text("Address copied. Spill the beans.").fixedSize() }
                }
                .frame(height: 18)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .foregroundStyle(theme.muted)
        .lineLimit(1)
        .cursor(.pointingHand)
        .hintCard(.feedback)
        .accessibilityLabel("Feedback and bugs, \(Self.address)")
        .accessibilityHint("Copies the email address")
        .frame(maxWidth: .infinity)
    }

    private var invitation: Text {
        Text("Idea? Bug? Fly in your coffee?") + Text(verbatim: " ")
            + Text(verbatim: Self.address).underline().foregroundStyle(theme.text)
    }

    private func copy() {
        pasteboard.clearContents()
        pasteboard.setString(Self.address, forType: .string)
        showsCopied = true
        announce(String(localized: "Address copied. Spill the beans."))
        hidingCopied?.cancel()
        hidingCopied = Task {
            // Throws when another click cancels this task, and then the newer one goes back.
            guard (try? await Task.sleep(for: .seconds(1.6))) != nil else { return }
            showsCopied = false
        }
    }

    /// High, or VoiceOver would drop it for what it says about the press itself.
    static func announceToVoiceOver(_ text: String) {
        var message = AttributedString(text)
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
    }
}
