import AppKit
import SwiftUI

/// The command in the terminal pane, between a `$` and a block cursor.
///
/// The text is only the command. The `$` and the cursor are drawn around it, so they can't be
/// selected or copied. A mouse copy gives the text as shown, so with `-w`, which "Copy command"
/// leaves out. SwiftUI's `Text` can't do this: it has no indent for the first line, and everything
/// inside it gets copied.
struct CommandText: NSViewRepresentable {
    let command: String

    func makeNSView(context: Context) -> CommandTextView { .make() }

    func updateNSView(_ view: CommandTextView, context: Context) {
        view.show(command)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: CommandTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: nsView.height(forWidth: width))
    }
}

// @preconcurrency: AppKit doesn't say that it calls this delegate on the main thread. Swift checks it when it runs.
final class CommandTextView: NSTextView, @preconcurrency NSLayoutManagerDelegate {
    private static let commandFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
    private static let prompt = NSAttributedString(
        string: "$ ", attributes: [.font: commandFont, .foregroundColor: NSColor(Theme.clay)])
    private static let lineSpacing = 5.0
    /// A block of 7 × 13 after a gap of 2. It goes 2 below the line the letters stand on.
    private static let cursorSize = CGSize(width: 7, height: 13)
    private static let cursorGap = 2.0
    private static let cursorDrop = 2.0
    /// The cursor is taller than the letters, so the line it stands on starts this much lower.
    private static let cursorLineShift = 2.0

    static func make() -> CommandTextView {
        // The older of the two text engines. It tells where each letter is in one call.
        let view = CommandTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isRichText = false
        view.drawsBackground = false
        // The system's own pair, made to be read together: the command's gray is too close to the background.
        view.selectedTextAttributes = [
            .backgroundColor: NSColor.selectedTextBackgroundColor, .foregroundColor: NSColor.selectedTextColor,
        ]
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.layoutManager?.delegate = view
        return view
    }

    func show(_ command: String) {
        // Without a command there is nothing to select: no I-beam, and the window can be dragged by the line.
        // A new view is selectable and empty, so this comes before the guard.
        isSelectable = !command.isEmpty
        // Setting the same text again would drop the selection.
        guard command != string else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = Self.prompt.size().width
        paragraph.lineSpacing = Self.lineSpacing
        textStorage?.setAttributedString(NSAttributedString(string: command, attributes: [
            .font: Self.commandFont, .foregroundColor: NSColor(Theme.terminalCommand), .paragraphStyle: paragraph,
        ]))
        needsDisplay = true
    }

    func height(forWidth width: CGFloat) -> CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: textContainer)
        return max(layoutManager.usedRect(for: textContainer).maxY, cursorRect?.maxY ?? 0).rounded(.up)
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect usedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer, forGlyphRange glyphs: NSRange
    ) -> Bool {
        let isLastLine = NSMaxRange(glyphs) == layoutManager.numberOfGlyphs
        guard isLastLine, cursorFits(after: usedRect.pointee.maxX, in: textContainer) else { return false }
        lineRect.pointee.size.height += Self.cursorLineShift
        usedRect.pointee.size.height += Self.cursorLineShift
        baselineOffset.pointee += Self.cursorLineShift
        return true
    }

    private func cursorFits(after x: CGFloat, in container: NSTextContainer) -> Bool {
        x + Self.cursorGap + Self.cursorSize.width <= container.size.width
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if let first = string.isEmpty ? emptyBaseline : baseline(ofGlyph: 0) {
            Self.prompt.draw(at: CGPoint(x: 0, y: first - Self.commandFont.ascender))
        }
        if let cursorRect {
            NSColor(Theme.clay).setFill()
            cursorRect.fill()
        }
    }

    private func baseline(ofGlyph glyph: Int) -> CGFloat? {
        guard let layoutManager, glyph >= 0, glyph < layoutManager.numberOfGlyphs else { return nil }
        return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            + layoutManager.location(forGlyphAt: glyph).y
    }

    /// Right after the last letter, or alone on the next line when it doesn't fit.
    private var cursorRect: CGRect? {
        guard let layoutManager, let textContainer else { return nil }
        let last = layoutManager.numberOfGlyphs - 1
        if last < 0 {
            return cursorRect(x: Self.prompt.size().width, baseline: emptyBaseline)
        }
        guard var baseline = baseline(ofGlyph: last) else { return nil }
        var x = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: last, length: 1), in: textContainer).maxX
        if !cursorFits(after: x, in: textContainer) {
            x = 0
            baseline += layoutManager.defaultLineHeight(for: Self.commandFont) + Self.lineSpacing + Self.cursorLineShift
        }
        return cursorRect(x: x, baseline: baseline)
    }

    /// Where the letters would stand if there were any.
    private var emptyBaseline: CGFloat {
        (layoutManager?.defaultBaselineOffset(for: Self.commandFont) ?? 0) + Self.cursorLineShift
    }

    private func cursorRect(x: CGFloat, baseline: CGFloat) -> CGRect {
        CGRect(
            x: x + Self.cursorGap, y: baseline + Self.cursorDrop - Self.cursorSize.height,
            width: Self.cursorSize.width, height: Self.cursorSize.height)
    }
}
