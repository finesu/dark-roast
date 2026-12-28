import AppKit
import XCTest
@testable import DarkRoast

/// Presses the texts of the app's own windows. `PointerTests` makes windows of its own, and those have a plain
/// title bar. The title bars of the app are colored or transparent, and macOS doesn't move such a window by itself.
///
/// Controls are not pressed here, because in these windows they are real.
@MainActor
final class RealWindowDragTests: XCTestCase {
    private var main: NSWindow!
    private var about: NSWindow?

    override func setUp() async throws {
        await wait("the main window") { self.mainWindow?.isVisible == true }
        main = try XCTUnwrap(mainWindow)
        swapPerformDrag()
        draggedWindows = []
    }

    override func tearDown() async throws {
        swapPerformDrag()
        about?.close()
    }

    func testTitleOfTheMainWindowMovesIt() async throws {
        try await press(main, titleCenter)
        XCTAssertEqual(draggedWindows, [main])
    }

    /// The second press belongs to macOS: what a double click on a title does is a system setting.
    func testDoubleClickOnTheTitleStartsOneDrag() async throws {
        try await press(main, titleCenter)
        try await press(main, titleCenter, clickCount: 2)
        XCTAssertEqual(draggedWindows, [main])
    }

    /// Not pressed, because that closes the window. The title's drag begins only on a text.
    func testWindowButtonsGetTheirOwnPresses() throws {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            let button = try XCTUnwrap(main.standardWindowButton(kind))
            let center = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            XCTAssertIdentical(main.contentView?.superview?.hitTest(center), button)
        }
    }

    func testTextsOfTheMainWindowMoveIt() async throws {
        let texts = [
            "beside the title": CGPoint(x: 250, y: -16), "heading": CGPoint(x: 140, y: 25),
            "summary": CGPoint(x: 140, y: 48), "Display": CGPoint(x: 30, y: 150), "Time": CGPoint(x: 30, y: 187),
            "hint": CGPoint(x: 60, y: 222), "terminal header": CGPoint(x: 170, y: 330),
        ]
        for (name, point) in texts {
            draggedWindows = []
            try await press(main, CGPoint(x: point.x, y: main.contentLayoutRect.height - point.y))
            XCTAssertEqual(draggedWindows, [main], name)
        }
    }

    func testTextsOfAboutMoveIt() async throws {
        let item = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu?.items.first { $0.title == "About Dark Roast" })
        NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item)
        await wait("About") { NSApp.windows.contains { $0.title == "About Dark Roast" && $0.isVisible } }
        let about = try XCTUnwrap(NSApp.windows.first { $0.title == "About Dark Roast" })
        self.about = about
        // A text first: the very first press in a new About window doesn't get to its views.
        let texts = [("heading", 172.0), ("icon", 90), ("version", 196), ("tagline", 225), ("credit", 350), ("title bar", 16)]
        for (name, top) in texts {
            draggedWindows = []
            try await press(about, CGPoint(x: 150, y: about.frame.height - top))
            XCTAssertEqual(draggedWindows, [about], name)
        }
    }

    // MARK: Helpers

    private var mainWindow: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == AppDelegate.mainWindowID } }

    private var titleCenter: CGPoint {
        get throws {
            func find(_ view: NSView) -> NSTextField? {
                if let field = view as? NSTextField, field.stringValue == main.title { return field }
                return view.subviews.lazy.compactMap(find).first
            }
            let title = try XCTUnwrap(find(try XCTUnwrap(main.contentView?.superview)), "No title")
            return title.convert(CGPoint(x: title.bounds.midX, y: title.bounds.midY), to: nil)
        }
    }

    private func press(_ window: NSWindow, _ point: CGPoint, clickCount: Int = 1) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1)),
                atStart: false)
        }
        try await Task.sleep(for: .milliseconds(150))
    }

    /// SwiftUI makes the main window, so the test can't bring its own class. Called twice, it puts the original back.
    private func swapPerformDrag() {
        guard let original = class_getInstanceMethod(NSWindow.self, #selector(NSWindow.performDrag(with:))),
              let stand = class_getInstanceMethod(NSWindow.self, #selector(NSWindow.recordDrag(with:)))
        else { return XCTFail("No performDrag") }
        method_exchangeImplementations(original, stand)
    }

    private func wait(
        _ what: String, file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool
    ) async {
        for _ in 0..<250 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTFail("Waited 5 seconds for: \(what)", file: file, line: line)
    }
}

@MainActor private var draggedWindows: [NSWindow] = []

private extension NSWindow {
    /// In place of `performDrag`: writes the window down and doesn't move it.
    @objc func recordDrag(with event: NSEvent) { draggedWindows.append(self) }
}
