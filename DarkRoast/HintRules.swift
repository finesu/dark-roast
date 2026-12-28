import CoreGraphics

/// Which card is shown, and when. Pure: the time is passed in, and whoever uses it calls `tick` at `deadline`.
struct HintTiming {
    typealias Instant = ContinuousClock.Instant

    static let showDelay = Duration.milliseconds(400)
    static let hideDelay = Duration.milliseconds(120)
    /// How soon after Tab a control has to get the focus. Later it came from the code, as when Stop becomes Start.
    static let tabReach = Duration.milliseconds(250)

    private enum Source { case pointer, keyboard }
    /// Nil hides the card.
    private struct Change { let hint: ControlHint?, time: Instant }

    private(set) var shown: ControlHint?
    private var next: Change?
    /// Who asked last. A pointer that leaves a control doesn't hide the card that Tab has opened, and the other way round.
    private var source = Source.pointer
    private(set) var hovered: ControlHint?
    /// After a press the pointer brings no card until it is over something else. This is about the place and not about
    /// the control: the press can put another control under a pointer that hasn't moved.
    private var isBlocked = false
    private var lastTab: Instant?

    /// When something changes by itself.
    var deadline: Instant? { next?.time }

    /// The pointer has moved. Nil when it is over no control.
    mutating func pointerMoved(over hint: ControlHint?, at now: Instant) {
        guard hint != hovered else { return }
        hovered = hint
        isBlocked = false
        ask(for: hint, from: .pointer, at: now)
    }

    /// The controls have changed, not the pointer.
    mutating func controlsChanged(to present: Set<ControlHint>, under hint: ControlHint?, at now: Instant) {
        if let shown, !present.contains(shown) { self.shown = nil; next = nil }
        if let coming = next?.hint, !present.contains(coming) { next = nil }
        // A control that appears under a resting pointer brings no card, unless there was one before it.
        guard isBlocked || hovered != nil, hint != hovered else { return }
        hovered = hint
        // The pointer hasn't done anything, so it doesn't take the card from Tab.
        if !isBlocked, source == .pointer { ask(for: hint, from: .pointer, at: now) }
    }

    mutating func tabPressed(at now: Instant) { lastTab = now }

    /// Another control has the keyboard focus, or none has.
    mutating func focusMoved(to hint: ControlHint?, at now: Instant) {
        guard let hint else { return ask(for: nil, from: .keyboard, at: now) }
        let isFromTab = lastTab.map { now - $0 <= Self.tabReach } ?? false
        // One Tab moves the focus once.
        lastTab = nil
        ask(for: isFromTab ? hint : nil, from: .keyboard, at: now)
    }

    /// A mouse button, Space, Return or Esc. Also when the window moves or isn't the active one any more.
    /// `hint` is the control under the pointer. The pointer may not have moved over it yet: a click can come first.
    mutating func dismiss(under hint: ControlHint?) {
        shown = nil
        next = nil
        lastTab = nil
        hovered = hint
        isBlocked = true
    }

    mutating func tick(at now: Instant) {
        guard let next, next.time <= now else { return }
        shown = next.hint
        self.next = nil
    }

    private mutating func ask(for hint: ControlHint?, from source: Source, at now: Instant) {
        if let hint {
            self.source = source
            if shown == nil {
                next = Change(hint: hint, time: now + Self.showDelay)
            } else {
                shown = hint
                next = nil
            }
        } else if source == self.source {
            next = shown == nil ? nil : Change(hint: nil, time: now + Self.hideDelay)
        }
    }
}

/// Where the card goes, in screen coordinates: they start at the bottom.
struct HintPlacement: Equatable {
    static let gap = 12.0
    static let screenMargin = 8.0
    /// From the arrow's middle to the card's corner.
    static let arrowInset = 14.0

    enum Side { case left, right }
    let side: Side
    let card: CGRect
    /// The arrow's middle, from the top of the card.
    let arrow: Double

    /// Beside the window, so it never covers a control. Nil when there is no room on either side.
    init?(size: CGSize, control: CGRect, window: CGRect, visibleScreen: CGRect) {
        let room = visibleScreen.insetBy(dx: Self.screenMargin, dy: Self.screenMargin)
        let right = window.maxX + Self.gap
        let left = window.minX - Self.gap - size.width
        let x: Double
        if right + size.width <= room.maxX {
            (side, x) = (.right, right)
        } else if left >= room.minX {
            (side, x) = (.left, left)
        } else {
            return nil
        }
        let y = max(room.minY, min(control.midY - size.height / 2, room.maxY - size.height))
        card = CGRect(origin: CGPoint(x: x, y: y), size: size)
        arrow = max(Self.arrowInset, min(card.maxY - control.midY, size.height - Self.arrowInset))
    }
}
