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
        private var fallback: DragFallback?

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
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(
                self, selector: #selector(macOSMovesWindow), name: NSWindow.willMoveNotification, object: window)
            let events: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            monitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
                if let self, let window = self.window, event.window == window { self.watch(event, in: window) }
                return event
            }
        }

        private func watch(_ event: NSEvent, in window: NSWindow) {
            switch event.type {
            case .leftMouseDown:
                fallback = nil
                // The second press of a double click is for macOS alone.
                guard event.clickCount == 1, let drag = drag(at: event.locationInWindow, in: window) else { return }
                fallback = DragFallback(mouse: mouse(in: window), window: window.frame.origin)
                if drag == .ours { window.performDrag(with: event) }
            case .leftMouseDragged:
                let mouse = mouse(in: window)
                guard var origin = fallback?.origin(for: mouse) else { return }
                // Not under the menu bar, where the title can't be reached any more.
                if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
                    origin.y = min(origin.y, screen.visibleFrame.maxY - window.frame.height)
                }
                window.setFrameOrigin(origin)
            default:
                fallback = nil
            }
        }

        /// On the screen, and now: the place in an event is out of date once the window has moved.
        private func mouse(in window: NSWindow) -> CGPoint {
            window.convertPoint(toScreen: window.mouseLocationOutsideOfEventStream)
        }

        @objc private func macOSMovesWindow() { fallback?.isTaken = true }

        /// Who starts the drag.
        private enum Drag { case ours, appKits }

        /// Nil on a control.
        private func drag(at point: CGPoint, in window: NSWindow) -> Drag? {
            guard let content = window.contentView, let hit = content.superview?.hitTest(point) else { return nil }
            // AppKit drags by the title bar itself, except by the text in it. Usually macOS does that part, but not when
            // the bar is transparent, and `toolbarBackground` makes it so.
            if point.y > window.contentLayoutRect.maxY {
                return hit is NSTextField ? .ours : hit is NSButton ? nil : .appKits
            }
            if let text = hit as? NSTextView, text.isSelectable { return nil }
            let isControl = !hit.isDescendant(of: content) || hit is NSScroller
                || controls.contains { $0.frame.contains(convert(point, from: nil)) }
            return isControl ? nil : .ours
        }
    }
}

/// Where the window goes when macOS doesn't take a drag. From macOS 27.2 on it is reported to ignore some calls of
/// `performDrag` (Apple's number for it is FB25207761). When it does take one, it says so with `willMoveNotification`.
struct DragFallback {
    /// Where both were when the button went down, on the screen.
    let mouse: CGPoint
    let window: CGPoint
    /// macOS moves the window, so the app must not.
    var isTaken = false
    private var hasMoved = false

    init(mouse: CGPoint, window: CGPoint) {
        self.mouse = mouse
        self.window = window
    }

    /// Nil while the window has to stay: a click shakes a little, and macOS gets these 3 points to answer.
    mutating func origin(for now: CGPoint) -> CGPoint? {
        let x = now.x - mouse.x, y = now.y - mouse.y
        if hypot(x, y) > 3 { hasMoved = true }
        return hasMoved && !isTaken ? CGPoint(x: window.x + x, y: window.y + y) : nil
    }
}
