import Observation
import SwiftUI

/// Whether a button looks pressed. It follows the real press, but lets go a moment later.
///
/// A tap on the trackpad is over before anyone could see it. And Start is gone as soon as it is released, so Stop,
/// which takes its place, shares this with it: Stop appears pressed and comes back up, as if it were one button.
@MainActor @Observable
final class PressLook {
    static let hold = Duration.milliseconds(80)

    private(set) var isDown = false
    @ObservationIgnored private var release: Task<Void, Never>?

    func pressed() {
        release?.cancel()
        release = nil
        isDown = true
    }

    func released() {
        guard isDown else { return }
        release?.cancel()
        release = Task { [weak self] in
            // Throws when a new press cancels this task.
            guard (try? await Task.sleep(for: Self.hold)) != nil else { return }
            self?.isDown = false
        }
    }

    /// With Reduce Motion only the color changes.
    nonisolated static func scale(isDown: Bool, smallest: Double, reduceMotion: Bool) -> Double {
        isDown && !reduceMotion ? smallest : 1
    }
}

/// Shrinks a button a little and changes its color while it looks pressed.
struct PressEffect: ViewModifier {
    let isPressed: Bool
    let smallest: Double
    let cornerRadius: Double
    /// Nil is the usual darkening.
    var color: Color?
    var strength = 1.0
    /// The look of a button that shares it with others.
    var shared: PressLook?
    @State private var own = PressLook()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var look: PressLook { shared ?? own }

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(color ?? Theme.of(colorScheme).pressed)
                    .opacity(look.isDown ? strength : 0)
            }
            .scaleEffect(PressLook.scale(isDown: look.isDown, smallest: smallest, reduceMotion: reduceMotion))
            .animation(look.isDown ? .easeOut(duration: 0.05) : .spring(duration: 0.3, bounce: 0.25), value: look.isDown)
            // Outside the scale, so the button keeps its full size for the mouse. Otherwise a press at the very edge
            // would shrink away from the mouse, and its release wouldn't count.
            .contentShape(.rect)
            .onChange(of: isPressed) { isPressed ? look.pressed() : look.released() }
            // A button that goes away while it is held never hears of the release.
            .onDisappear { look.released() }
    }
}

/// For the tiles and the segments: no look of its own, only the press, and that more subtle than on the big buttons.
struct SubtlePressStyle: ButtonStyle {
    let cornerRadius: Double

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(
            PressEffect(isPressed: configuration.isPressed, smallest: 0.985, cornerRadius: cornerRadius, strength: 0.6))
    }
}
