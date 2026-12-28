import AppKit
import SwiftUI

extension View {
    /// Tells `movesWindow` that this is a control: the window can't be dragged by it, and the mouse gets this cursor.
    func cursor(_ cursor: NSCursor) -> some View { modifier(ControlCursor(cursor: cursor)) }

    /// Makes the window move when it is dragged by any place that isn't a control. Plain texts and shapes
    /// are in the way of the mouse, so they need `allowsHitTesting(false)`.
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

    var controls: [Control] = []

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) { view.controls = controls }

    final class Area: NSView {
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

        /// A disabled control lets the press through to here.
        override func mouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            if !controls.contains(where: { $0.frame.contains(point) }) { window?.performDrag(with: event) }
        }

        /// Works also when the press brings the window to the front, like the title bar.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}
