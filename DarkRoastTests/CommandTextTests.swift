import AppKit
import XCTest
@testable import DarkRoast

final class CommandTextTests: XCTestCase {
    /// Selecting everything and copying gives the command alone: no "$ " and no character for the cursor.
    /// Uses its own pasteboard, so the tests never touch the user's clipboard.
    @MainActor
    func testCopiedSelectionIsExactlyTheCommand() {
        let command = CaffeinateSettings().shellLine
        let view = CommandTextView.make()
        view.show(command)
        view.selectAll(nil)

        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        XCTAssertTrue(view.writeSelection(to: pasteboard, types: view.writablePasteboardTypes))
        XCTAssertEqual(pasteboard.string(forType: .string), command)
    }

    /// 4.5:1 is the usual minimum for readable text. The background follows this Mac's highlight color.
    @MainActor
    func testSelectedTextIsReadableInBothAppearances() throws {
        let attributes = CommandTextView.make().selectedTextAttributes
        let text = try XCTUnwrap(attributes[.foregroundColor] as? NSColor)
        let background = try XCTUnwrap(attributes[.backgroundColor] as? NSColor)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            var contrast = 0.0
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                let (a, b) = (luminance(text), luminance(background))
                contrast = (max(a, b) + 0.05) / (min(a, b) + 0.05)
            }
            print("Contrast of selected text, \(name.rawValue): \(contrast)")
            XCTAssertGreaterThanOrEqual(contrast, 4.5, name.rawValue)
        }
    }

    /// Relative luminance from WCAG, the accessibility guidelines.
    private func luminance(_ color: NSColor) -> Double {
        guard let rgb = color.usingColorSpace(.sRGB) else { return .nan }
        func linear(_ part: CGFloat) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
    }
}
