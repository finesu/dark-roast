import AppKit
import SwiftUI

extension View {
    /// Tells `movesWindow` that this is a control: the window can't be dragged by it, and the mouse gets this cursor.
    func cursor(_ cursor: NSCursor) -> some View { modifier(ControlCursor(cursor: cursor)) }

    /// Makes the window move when it is dragged by any place that isn't a control, its title too.
    func movesWindow() -> some View {
        backgroundPreferenceValue(ControlAreas.self) { areas in
            GeometryReader { geometry in
                WindowDrag(controls: areas.map { .init(frame: geometry[$0.bounds], cursor: $0.cursor) })
            }
        }
    }
}

private struct ControlCursor: ViewModifier {
    let cursor: NSCursor
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.anchorPreference(key: ControlAreas.self, value: .bounds) {
            [.init(bounds: $0, cursor: isEnabled ? cursor : .arrow)]
        }
    }
}

private struct ControlAreas: PreferenceKey {
    struct Area {
        let bounds: Anchor<CGRect>
        let cursor: NSCursor
    }

    static var defaultValue: [Area] { [] }
    static func reduce(value: inout [Area], nextValue: () -> [Area]) { value += nextValue() }
}

/// Lies behind the content. macOS 14 has no SwiftUI setting for dragging or for cursors.
///
/// One view that stays knows all the controls. With a small view behind each control the cursor got stuck as an arrow
/// when Start became Stop, because AppKit doesn't find views that SwiftUI adds later.
struct WindowDrag: NSViewRepresentable {
    struct Control: Equatable {
        let frame: CGRect
        let cursor: NSCursor
    }

    let controls: [Control]

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) { view.controls = controls }

    final class Area: NSView {
        private var monitor: Any?

        var controls: [Control] = [] {
            didSet { if controls != oldValue { window?.invalidateCursorRects(for: self) } }
        }

        /// SwiftUI counts from the top.
        override var isFlipped: Bool { true }

        override func resetCursorRects() {
            // AppKit keeps the old ones, and then the hand stays where a button was.
            discardCursorRects()
            for control in controls { addCursorRect(control.frame, cursor: control.cursor) }
        }

        /// Looks at the presses before the views get them. The texts are in front of this view, and letting presses
        /// through them would hide them from VoiceOver too.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                // The second press of a double click is for macOS alone.
                if let self, let window = self.window, event.window == window, event.clickCount == 1,
                   self.startsDrag(at: event.locationInWindow, in: window) { window.performDrag(with: event) }
                return event
            }
        }

        private func startsDrag(at point: CGPoint, in window: NSWindow) -> Bool {
            guard let content = window.contentView, let hit = content.superview?.hitTest(point) else { return false }
            // AppKit drags by the title bar itself, except by the text in it. Usually macOS does that part, but not when
            // the bar is transparent, and `toolbarBackground` makes it so.
            if point.y > window.contentLayoutRect.maxY { return hit is NSTextField }
            if let text = hit as? NSTextView, text.isSelectable { return false }
            return hit.isDescendant(of: content) && !(hit is NSScroller)
                && !controls.contains { $0.frame.contains(convert(point, from: nil)) }
        }
    }
}
