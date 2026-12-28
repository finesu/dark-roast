import AppKit
import XCTest
@testable import DarkRoast

/// Asks the running app what macOS asks after a click on the Dock icon. Uses the app's own windows,
/// because only SwiftUI can open the main one.
@MainActor
final class DockClickTests: XCTestCase {
    private var main: NSWindow!
    private var about: NSWindow?

    override func setUp() async throws {
        await wait("the main window") { self.mainWindow?.isVisible == true }
        main = try XCTUnwrap(mainWindow)
    }

    /// The other tests expect the app as it was.
    override func tearDown() async throws {
        about?.close()
        clickDock()
        await wait("the main window") { self.mainWindow?.isVisible == true }
    }

    func testVisibleMainWindowStaysBehindAbout() async throws {
        try await openAbout()
        try checkAboutIsInFront("after About opened")
        clickDock()
        try await Task.sleep(for: .milliseconds(500))
        try checkAboutIsInFront("after the Dock click")
    }

    func testClosedMainWindowOpens() async throws {
        for withAbout in [false, true] {
            if withAbout { try await openAbout() }
            mainWindow?.close()
            await wait("closed") { self.mainWindow?.isVisible != true }
            clickDock()
            await wait("open again") { self.mainWindow?.isVisible == true }
        }
    }

    func testMinimizedMainWindowOpens() async throws {
        for withAbout in [false, true] {
            if withAbout { try await openAbout() }
            mainWindow?.miniaturize(nil)
            await wait("minimized") { self.mainWindow?.isMiniaturized == true && self.mainWindow?.isVisible == false }
            clickDock()
            await wait("open again") { self.mainWindow?.isMiniaturized == false && self.mainWindow?.isVisible == true }
        }
    }

    // MARK: Helpers

    /// `orderedWindows` has closed and hidden windows too, after the visible ones. So a window that isn't on the screen
    /// at all, because someone closed it or hid the app during the test, would look like one that is behind.
    private func checkAboutIsInFront(_ when: String, line: UInt = #line) throws {
        let about = try XCTUnwrap(about)
        let state = "\(when). App hidden: \(NSApp.isHidden), active: \(NSApp.isActive), "
            + "on this Space: About \(about.isOnActiveSpace), main \(main.isOnActiveSpace)"
        XCTAssertTrue(about.isVisible, "About isn't on the screen \(state)", line: line)
        XCTAssertTrue(main.isVisible, "The main window isn't on the screen \(state)", line: line)
        let order = NSApp.orderedWindows
        XCTAssertLessThan(
            try XCTUnwrap(order.firstIndex(of: about)), try XCTUnwrap(order.firstIndex(of: main)),
            "About is behind \(state)", line: line)
    }

    private var mainWindow: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == AppDelegate.mainWindowID } }

    private func clickDock() {
        let hasVisibleWindows = NSApp.windows.contains(where: \.isVisible)
        _ = NSApp.delegate?.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: hasVisibleWindows)
    }

    private func openAbout() async throws {
        let item = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu?.items.first { $0.title == "About Dark Roast" })
        NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item)
        await wait("About") { NSApp.windows.contains { $0.title == "About Dark Roast" && $0.isVisible } }
        about = NSApp.windows.first { $0.title == "About Dark Roast" }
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
