import AppKit
import SwiftUI

/// One of the three flag tiles: `-i`, `-m`, `-s`.
struct FlagTile: View {
    let flag: String
    let label: String
    let hint: ControlHint
    let voiceOverHint: LocalizedStringKey
    @Binding var isOn: Bool
    let theme: Theme

    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(flag).font(.system(size: 15, weight: .semibold, design: .monospaced))
                    Spacer(minLength: 0)
                    Circle()
                        .strokeBorder(isOn ? theme.accent : theme.off, lineWidth: isOn ? 4 : 1.5)
                        .frame(width: 14, height: 14)
                }
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(isOn ? theme.tint : .clear, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isOn ? theme.accent : theme.line) }
        }
        .buttonStyle(SubtlePressStyle(cornerRadius: 10))
        .cursor(.pointingHand)
        .hintCard(hint)
        .accessibilityHint(voiceOverHint)
        .accessibilityLabel(Text(verbatim: "\(flag), \(label)"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A label and a track with equal segments, one of them selected. The last one can be a view of its own.
struct SegmentedRow<Value: Hashable, Last: View>: View {
    let name: String
    let options: [(value: Value, label: String, hint: ControlHint)]
    @Binding var selection: Value
    /// The last view is in use, so it looks selected, although it may not be the choice yet.
    var isLastInUse = false
    let theme: Theme
    @ViewBuilder var last: Last

    /// The one segment that looks selected. What isn't among the options belongs to the last view.
    private var lit: Int {
        isLastInUse ? options.count : options.firstIndex { $0.value == selection } ?? options.count
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(theme.muted)
                .frame(width: 50, alignment: .leading)
                .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                    segment(option.label, value: option.value, isLit: index == lit)
                        .hintCard(option.hint)
                }
                last
            }
            .background {
                Highlight(
                    index: lit, count: options.count + (Last.self == EmptyView.self ? 0 : 1),
                    hasRing: isLastInUse, theme: theme)
            }
            .padding(2)
            .background(theme.track, in: .rect(cornerRadius: 9))
        }
    }

    private func segment(_ label: String, value: Value, isLit: Bool) -> some View {
        Button { selection = value } label: {
            Text(label)
                .font(.system(size: 12))
                .segment(isLit: isLit, theme: theme)
        }
        .buttonStyle(SubtlePressStyle(cornerRadius: 7))
        .cursor(.pointingHand)
        .accessibilityLabel(Text(verbatim: "\(name): \(label)"))
        // The real choice, also while the plate is at the hours field.
        .accessibilityAddTraits(selection == value ? .isSelected : [])
    }
}

/// The plate under the selected segment. There is one for the whole track, so it can slide to the next choice.
struct Highlight: View {
    let index: Int
    let count: Int
    /// Around the hours field while it is typed into.
    let hasRing: Bool
    let theme: Theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { track in
            let width = track.size.width / Double(count)
            ZStack {
                RoundedRectangle(cornerRadius: 7)
                    .fill(theme.selected)
                    .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                    .overlay {
                        if hasRing { RoundedRectangle(cornerRadius: 7).strokeBorder(theme.accent, lineWidth: 1.5) }
                    }
                    .frame(width: width)
                    .offset(x: width * Double(index))
                    // With a new id it is another plate: the old one goes at once, so there are never two.
                    .id(reduceMotion ? index : 0)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            // Bound to the index, so nothing moves when the window appears.
            .animation(Self.animation(reduceMotion: reduceMotion), value: index)
        }
    }

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(duration: 0.35, bounce: 0.15)
    }
}

extension View {
    /// One segment in the track. All of it is clickable. The plate behind it is the track's.
    func segment(isLit: Bool, theme: Theme) -> some View {
        frame(maxWidth: .infinity)
            .frame(height: 28)
            .animation(.easeInOut(duration: 0.2)) { $0.foregroundStyle(isLit ? theme.text : theme.muted) }
            .contentShape(.rect)
    }
}

/// The buttons in the row: the filled Start and Stop, the tinted Restart and Display off, the outlined Kill all.
struct BoxButtonStyle: ButtonStyle {
    let fill: Color
    let text: Color
    let border: Color
    let isWide: Bool
    var isBold = false
    var height = 36.0
    /// The color over a pressed button, if not the usual one.
    var pressed: Color?
    /// For buttons that take each other's place.
    var look: PressLook?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: isBold ? .semibold : .regular))
            .foregroundStyle(text)
            // A row first offers each button an equal part. That is too little for a long Kill all, and it would wrap.
            .fixedSize(horizontal: !isWide, vertical: false)
            .padding(.horizontal, 14)
            .frame(maxWidth: isWide ? .infinity : nil)
            .frame(height: height)
            .background(fill, in: .rect(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(border) }
            .modifier(PressEffect(
                isPressed: configuration.isPressed, smallest: 0.97, cornerRadius: 9, color: pressed, shared: look))
            .opacity(isEnabled ? 1 : 0.4)
            .cursor(.pointingHand)
    }
}

/// The checkbox from the design. The system one has a different size and turns gray in an inactive window.
struct CheckboxStyle: ToggleStyle {
    let theme: Theme

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .top, spacing: 8) {
                box(isOn: configuration.isOn)
                configuration.label.multilineTextAlignment(.leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .cursor(.pointingHand)
        // VoiceOver reads a checkbox, not a button.
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox)
        }
    }

    private func box(isOn: Bool) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(isOn ? Theme.checkbox : theme.card)
            .strokeBorder(isOn ? .clear : theme.off)
            .overlay {
                if isOn {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                }
            }
            .frame(width: 16, height: 16)
            .padding(.top, 2)
    }
}

/// Lets only the first click of a double click through to the buttons in front of it. They change after a click,
/// so the second one would land on another button: on Stop right after Start.
///
/// It stops the mouse events themselves. The buttons' actions don't look at the click count,
/// because the keyboard and VoiceOver press them too, without a mouse event.
struct SingleClicksOnly: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Area() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Area: NSView {
        private var monitor: Any?
        /// Whether the latest press was dropped. Its release goes the same way, wherever it lands: a button that got
        /// the press but not the release stays pressed, and the next click does nothing.
        private var dropsPress = false
        /// Whether the latest first click was in here. The buttons can make this area smaller, and then
        /// the second click lands on what has moved into their place.
        private var firstClickWasInside = false

        /// It only watches. AppKit asks one view for the cursor, and that has to be `WindowDrag` behind this one.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                guard let self else { return event }
                if event.type == .leftMouseDown {
                    let isInside = event.window == self.window
                        && self.bounds.contains(self.convert(event.locationInWindow, from: nil))
                    if event.clickCount == 1 { self.firstClickWasInside = isInside }
                    self.dropsPress = event.clickCount > 1 && (isInside || self.firstClickWasInside)
                }
                return self.dropsPress ? nil : event
            }
        }
    }
}

/// Lets a held Space press a button only once. While the key is down, macOS sends it again and again, and each time
/// it would press whatever button has the focus by then: Stop right after Start, or Kill all with a new list.
/// The key up goes through, or the button would stay pressed.
struct SinglePressesOnly: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Area() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Area: NSView {
        private static let space: UInt16 = 49
        private var monitor: Any?

        /// It only watches the keys, like `SingleClicksOnly` the clicks.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let window = self?.window, event.window == window, event.isARepeat, event.keyCode == Self.space
                else { return event }
                let isTyping = (window.firstResponder as? NSTextView)?.isEditable == true
                return isTyping ? event : nil
            }
        }
    }
}
