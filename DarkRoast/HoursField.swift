import AppKit
import SwiftUI

/// The last segment of the Time row: the user's own number of hours.
struct HoursField: View {
    let hours: Hours?
    let isSelected: Bool
    var isFocused: FocusState<Bool>.Binding
    let theme: Theme
    /// Gets nil when the field is empty.
    let onType: (Hours?) -> Void
    @State private var text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        hours: Hours?, isSelected: Bool, isFocused: FocusState<Bool>.Binding, theme: Theme,
        onType: @escaping (Hours?) -> Void
    ) {
        self.hours = hours
        self.isSelected = isSelected
        self.isFocused = isFocused
        self.theme = theme
        self.onType = onType
        _text = State(initialValue: Self.text(hours))
    }

    private static func text(_ hours: Hours?) -> String { hours.map { String($0.count) } ?? "" }

    var body: some View {
        let isLit = isSelected || isFocused.wrappedValue
        HStack(spacing: 3) {
            field
            Text("h").accessibilityHidden(true)
        }
        .font(.system(size: 12).monospacedDigit())
        .segment(isSelected: isLit, theme: theme)
        .overlay {
            if isFocused.wrappedValue {
                RoundedRectangle(cornerRadius: 7).strokeBorder(theme.accent, lineWidth: 1.5)
            }
        }
        // While typing, clicks go through to the field, so they can move the cursor.
        .overlay { FocusByClicks(isFocused: isFocused).allowsHitTesting(!isFocused.wrappedValue) }
        .cursor(.iBeam)
        .help("Your own number of hours, 1 to 99")
        .onChange(of: isFocused.wrappedValue) { _, isFocused in
            // Going back to a number that is already there selects it again.
            if isFocused, let hours { onType(hours) }
        }
    }

    private var field: some View {
        TextField("", text: $text)
            .textFieldStyle(.plain)
            .focused(isFocused)
            .tint(theme.accent)
            .multilineTextAlignment(.center)
            .frame(width: text.count > 1 ? 16 : 8)
            .overlay {
                if text.isEmpty && !isFocused.wrappedValue {
                    PulsingUnderscore(color: theme.muted, isMoving: !reduceMotion)
                        .fixedSize()
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityLabel("Custom hours, 1 to 99")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .onChange(of: text) {
                let hours = Hours(typed: text)
                text = Self.text(hours)
                onType(hours)
            }
            .onSubmit { isFocused.wrappedValue = false }
            .onExitCommand { isFocused.wrappedValue = false }
    }
}

/// The `_` of the empty field. Core Animation makes it pulse, because then macOS does the work outside this app.
/// With an animation of SwiftUI the open window took 17% of a CPU core all the time.
private struct PulsingUnderscore: NSViewRepresentable {
    let color: Color
    let isMoving: Bool

    func makeNSView(context: Context) -> Label {
        let label = Label(labelWithString: "_")
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        label.wantsLayer = true
        return label
    }

    func updateNSView(_ label: Label, context: Context) {
        label.textColor = NSColor(color)
        label.isMoving = isMoving
    }

    final class Label: NSTextField {
        var isMoving = false {
            didSet { if isMoving != oldValue { updateAnimation() } }
        }

        /// Leaving a window can drop the animation.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateAnimation()
        }

        private func updateAnimation() {
            layer?.removeAnimation(forKey: "pulse")
            guard isMoving, window != nil else { return }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1
            pulse.toValue = 0.15
            // One second there and one back.
            pulse.duration = 1
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            // Otherwise it stops for good when the window is hidden.
            pulse.isRemovedOnCompletion = false
            layer?.add(pulse, forKey: "pulse")
        }
    }
}

/// Lies over the whole segment. A click here starts typing, and a click anywhere else in the window
/// ends it. A Mac button doesn't take the focus from a text field, so without this the field would stay in use
/// while the user clicks Start.
private struct FocusByClicks: NSViewRepresentable {
    var isFocused: FocusState<Bool>.Binding

    func makeNSView(context: Context) -> Area { Area() }

    func updateNSView(_ view: Area, context: Context) {
        view.setFocus = { isFocused.wrappedValue = $0 }
        view.watchesOutside = isFocused.wrappedValue
    }

    static func dismantleNSView(_ view: Area, coordinator: ()) { view.watchesOutside = false }

    final class Area: NSView {
        var setFocus: (Bool) -> Void = { _ in }
        private var monitor: Any?

        var watchesOutside = false {
            didSet {
                guard watchesOutside != oldValue else { return }
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
                guard watchesOutside else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                    if let self, event.window == self.window,
                       !self.bounds.contains(self.convert(event.locationInWindow, from: nil)) { self.setFocus(false) }
                    return event
                }
            }
        }

        /// A new window puts the cursor into its first text field, unless it has been told where to begin.
        /// This view can't be typed into, so nothing gets the focus.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.initialFirstResponder = self
        }

        /// AppKit asks the view that gets the click, and until the field is in use that is this one.
        override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }

        override func mouseDown(with event: NSEvent) { setFocus(true) }

        /// Works also when the click brings the window to the front, like the buttons.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}
