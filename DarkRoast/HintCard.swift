import AppKit
import SwiftUI

extension View {
    /// Gives a control its card. Nil is no card for now.
    func hintCard(_ hint: ControlHint?) -> some View { modifier(HintSource(hint: hint)) }

    /// Shows the cards of all the controls inside, beside the window.
    func showsHintCards() -> some View {
        backgroundPreferenceValue(HintAreas.self) { areas in
            GeometryReader { geometry in
                HintTracker(controls: areas.map {
                    .init(hint: $0.hint, frame: geometry[$0.bounds], isFocused: $0.isFocused)
                })
            }
        }
    }
}

private struct HintSource: ViewModifier {
    let hint: ControlHint?
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .anchorPreference(key: HintAreas.self, value: .bounds) { bounds in
                hint.map { [.init(hint: $0, bounds: bounds, isFocused: isFocused)] } ?? []
            }
    }
}

private struct HintAreas: PreferenceKey {
    struct Area {
        let hint: ControlHint
        let bounds: Anchor<CGRect>
        let isFocused: Bool
    }

    static var defaultValue: [Area] { [] }
    static func reduce(value: inout [Area], nextValue: () -> [Area]) { value += nextValue() }
}

/// Lies behind the content, like `WindowDrag`, and for the same reason it is one view for all the controls.
/// It only watches: the events go on to the controls, and Esc to Cancel and the hours field.
struct HintTracker: NSViewRepresentable {
    struct Control: Equatable {
        let hint: ControlHint
        let frame: CGRect
        let isFocused: Bool
    }

    let controls: [Control]

    func makeNSView(context: Context) -> Area { Area() }

    func updateNSView(_ view: Area, context: Context) {
        view.reduceMotion = context.environment.accessibilityReduceMotion
        view.controls = controls
    }

    static func dismantleNSView(_ view: Area, coordinator: ()) { view.dismiss(under: nil) }

    final class Area: NSView {
        private enum Key { static let tab: UInt16 = 48, presses: Set<UInt16> = [36, 49, 53, 76] }

        private var timing = HintTiming()
        private(set) var panel: HintPanel?
        private var timer: Task<Void, Never>?
        private var monitor: Any?
        private var observers: [NSObjectProtocol] = []
        var reduceMotion = false

        var controls: [Control] = [] {
            didSet {
                guard controls != oldValue else { return }
                let now = ContinuousClock.now
                timing.controlsChanged(to: Set(controls.map(\.hint)), under: hintUnderPointer, at: now)
                let focused = controls.first(where: \.isFocused)?.hint
                if focused != oldValue.first(where: \.isFocused)?.hint { timing.focusMoved(to: focused, at: now) }
                update()
            }
        }

        init() {
            super.init(frame: .zero)
            // It follows the size of the view by itself.
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        }

        required init?(coder: NSCoder) { fatalError("Only made in code") }

        /// SwiftUI counts from the top.
        override var isFlipped: Bool { true }

        override func mouseEntered(with event: NSEvent) { pointerMoved(to: event.locationInWindow) }
        override func mouseMoved(with event: NSEvent) { pointerMoved(to: event.locationInWindow) }
        /// The place counts here too: macOS can say "exited" when only the size of the window has changed.
        override func mouseExited(with event: NSEvent) { pointerMoved(to: event.locationInWindow) }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            dismiss(under: nil)
            guard let window else { return }
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
            ) { [weak self] event in
                if let self, event.window == self.window { self.pressed(event) }
                return event
            }
            let changes: [(Notification.Name, Any)] = [
                (NSWindow.didMoveNotification, window), (NSWindow.didResignKeyNotification, window),
                (NSWindow.willCloseNotification, window), (NSWindow.willMiniaturizeNotification, window),
                (NSApplication.didResignActiveNotification, NSApp as Any),
            ]
            observers = changes.map { name, sender in
                NotificationCenter.default.addObserver(forName: name, object: sender, queue: nil) { [weak self] _ in
                    // AppKit sends these on the main thread.
                    MainActor.assumeIsolated { self?.dismiss(under: self?.hintUnderPointer) }
                }
            }
        }

        func dismiss(under hint: ControlHint?) {
            timing.dismiss(under: hint)
            update()
        }

        private func pressed(_ event: NSEvent) {
            guard event.type == .keyDown else { return dismiss(under: hint(at: event.locationInWindow)) }
            if event.keyCode == Key.tab {
                timing.tabPressed(at: .now)
            } else if Key.presses.contains(event.keyCode) {
                dismiss(under: hintUnderPointer)
            }
        }

        private func pointerMoved(to point: CGPoint) {
            let hint = window?.isKeyWindow == true ? hint(at: point) : nil
            // Most moves stay on the same control, and there is no need to measure the card again.
            guard hint != timing.hovered else { return }
            timing.pointerMoved(over: hint, at: .now)
            update()
        }

        private func hint(at point: CGPoint) -> ControlHint? {
            controls.first { $0.frame.contains(convert(point, from: nil)) }?.hint
        }

        private var hintUnderPointer: ControlHint? {
            window.flatMap { $0.isKeyWindow ? hint(at: $0.mouseLocationOutsideOfEventStream) : nil }
        }

        /// Brings the panel and the timer in line with the rules.
        private func update() {
            timer?.cancel()
            timer = nil
            showPanel()
            guard let deadline = timing.deadline else { return }
            timer = Task { [weak self] in
                // Throws when something else has happened by then.
                guard (try? await Task.sleep(until: deadline, clock: .continuous)) != nil else { return }
                self?.timing.tick(at: .now)
                self?.update()
            }
        }

        private func showPanel() {
            guard let hint = timing.shown, let window, window.isKeyWindow, let screen = window.screen,
                  let control = controls.first(where: { $0.hint == hint }),
                  let placement = HintPlacement(
                    size: HintCard.size(hint), control: window.convertToScreen(convert(control.frame, to: nil)),
                    window: window.frame, visibleScreen: screen.visibleFrame)
            else {
                panel?.orderOut(nil)
                return
            }
            let panel = panel ?? HintPanel()
            self.panel = panel
            panel.show(hint, at: placement, over: window, reduceMotion: reduceMotion)
        }
    }
}

/// The card's window. It takes no mouse, no keyboard and no place in the Windows menu, and VoiceOver doesn't see it:
/// the controls have their own texts for it.
final class HintPanel: NSPanel {
    static let fade = 0.12
    static let glide = 0.2
    /// Around the card, for the shadow and the arrow.
    private static let margin = 24.0
    /// Higher than any card, which stands in the middle. The panel keeps its size, so a glide only moves it.
    private static let size = CGSize(width: HintCard.width + 2 * margin, height: 170)

    private let content = NSHostingView(rootView: HintCard?.none)
    private(set) var hint: ControlHint?
    private(set) var placement: HintPlacement?

    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        // The card draws a softer one.
        hasShadow = false
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        collectionBehavior = [.transient, .ignoresCycle]
        animationBehavior = .none
        // `HintTracker` hides it by the main window.
        hidesOnDeactivate = false
        // As the content view itself, the hosting view would give the panel the size of the card.
        content.sizingOptions = []
        content.frame = CGRect(origin: .zero, size: Self.size)
        contentView = NSView(frame: content.frame)
        contentView?.addSubview(content)
        // Without this macOS lists the content among the windows, in place of the panel that is hidden below.
        contentView?.setAccessibilityChildren([])
    }

    override func isAccessibilityElement() -> Bool { false }
    override func isAccessibilityHidden() -> Bool { true }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// The empty margin may go over the edge of the screen. The card itself doesn't.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(_ hint: ControlHint, at placement: HintPlacement, over window: NSWindow, reduceMotion: Bool) {
        guard !isVisible || hint != self.hint || placement != self.placement else { return }
        let moves = placement.card.midY != self.placement?.card.midY || placement.side != self.placement?.side
        let glides = isVisible && !reduceMotion
        let fades = !isVisible || (reduceMotion && moves)
        self.hint = hint
        self.placement = placement
        // Light or dark, also when it changes while the card is open.
        appearanceSource = window
        content.rootView = HintCard(hint: hint, side: placement.side, arrow: placement.arrow)

        let frame = CGRect(
            x: placement.card.minX - Self.margin, y: (placement.card.midY - Self.size.height / 2).rounded(),
            width: Self.size.width, height: Self.size.height)
        NSAnimationContext.runAnimationGroup { context in
            // Zero also ends a glide that is still going on. A plain `setFrame` doesn't.
            context.duration = glides ? Self.glide : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().setFrame(frame, display: true)
        }
        guard fades else { return }
        alphaValue = 0
        order(.above, relativeTo: window.windowNumber)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fade
            animator().alphaValue = 1
        }
    }
}

/// What the panel shows. The arrow points at the control.
struct HintCard: View {
    static let width = 232.0
    let hint: ControlHint
    let side: HintPlacement.Side
    let arrow: Double
    @Environment(\.colorScheme) private var colorScheme

    /// Needed before the card can be placed.
    @MainActor static func size(_ hint: ControlHint) -> CGSize {
        NSHostingController(rootView: HintCard(hint: hint, side: .right, arrow: 0)).sizeThatFits(
            in: CGSize(width: width, height: .infinity))
    }

    var body: some View {
        let theme = Theme.of(colorScheme)
        let shape = CardShape(side: side, arrow: arrow)
        VStack(alignment: .leading, spacing: 3) {
            Text(hint.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.text)
            Text(hint.text).font(.system(size: 12)).foregroundStyle(theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 11, trailing: 12))
        .frame(width: Self.width, alignment: .leading)
        .background {
            shape.fill(theme.card).shadow(color: .black.opacity(0.18), radius: 9, y: 4)
        }
        .overlay { shape.stroke(theme.line, lineWidth: 0.5) }
        .accessibilityHidden(true)
    }
}

/// The card and its arrow in one outline, so no line runs between them.
private struct CardShape: Shape {
    let side: HintPlacement.Side
    let arrow: Double

    func path(in card: CGRect) -> Path {
        // A square of 10 points on its corner, half of it inside the card.
        let half = 10 / 2.0.squareRoot()
        let x = side == .right ? card.minX : card.maxX
        let y = card.minY + arrow
        let square = Path { path in
            path.addLines([
                CGPoint(x: x - half, y: y), CGPoint(x: x, y: y - half), CGPoint(x: x + half, y: y), CGPoint(x: x, y: y + half),
            ])
            path.closeSubpath()
        }
        return Path(roundedRect: card, cornerRadius: 10).union(square)
    }
}
