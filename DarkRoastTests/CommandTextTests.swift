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
}
