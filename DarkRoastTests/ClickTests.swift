import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Presses the buttons of a real window: with mouse events, and as VoiceOver does it.
/// `pmset` and `killall` are stand-ins that do nothing.
@MainActor
final class ClickTests: XCTestCase {
    /// The wide part of the button row. Start covers both halves. While running, Stop is on the left
    /// and Restart or Display off on the right.
    private let left = CGPoint(x: 70, y: 285)
    private let right = CGPoint(x: 190, y: 285)
    /// The -i tile. A double click there turns it off and on again.
    private let tile = CGPoint(x: 60, y: 100)

    private let copy = CGPoint(x: 268, y: 330)
    private let killAll = CGPoint(x: 285, y: 285)
    /// What Kill all finds. Made up, and `killall` does nothing here, so it stays in the list.
    private var listed: [CaffeinateProcess] = []

    private var brew: Brew!
    private var pasteboard: NSPasteboard!
    private var window: NSWindow!

    override func setUp() async throws {
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            killall: URL(filePath: "/usr/bin/true"), listProcesses: { [unowned self] in listed })
        pasteboard = .withUniqueName()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 453), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Click test"
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource(), pasteboard: pasteboard))
        window.orderBack(nil)
        try await pause()
    }

    override func tearDown() async throws {
        brew.stopBeforeQuit()
        window.close()
        pasteboard.releaseGlobally()
    }

    // MARK: Double clicks

    func testDoubleClickOnStartAndStopCountsOnce() async throws {
        try await doubleClick(right)
        let pid = try XCTUnwrap(brew.run?.pid, "The first click has to start it")
        // No second start, no Stop and no Display off.
        XCTAssertEqual(texts, ["$ caffeinate -ims -w \(getpid()) & pmset displaysleepnow", "[1] \(pid)"])

        try await doubleClick(left)
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(brew.log.count, 4)
    }

    /// After a restart Display off is in the place of Restart.
    func testDoubleClickOnRestartRestartsOnce() async throws {
        brew.start()
        let old = try XCTUnwrap(brew.run?.pid)
        brew.settings.diskSleep = false
        try await pause()
        try await doubleClick(right)
        let new = try XCTUnwrap(brew.run?.pid)
        XCTAssertNotEqual(old, new)
        XCTAssertEqual(texts.suffix(3), [
            "$ kill \(old)", "$ caffeinate -is -w \(getpid()) & pmset displaysleepnow", "[1] \(new)",
        ])
    }

    func testDoubleClickOnDisplayOffCountsOnce() async throws {
        brew.start()
        try await pause()
        try await doubleClick(right)
        XCTAssertEqual(texts.filter { $0 == "$ pmset displaysleepnow" }.count, 1)
    }

    /// The card takes the place of the row, right under the mouse.
    func testDoubleClickOnKillAllOnlyOpensTheCard() async throws {
        listed = [stranger]
        try await doubleClick(killAll)
        XCTAssertEqual(brew.killAllWarning, [stranger])
        XCTAssertEqual(brew.log, [])
    }

    /// The row is lower than the card, so Copy command moves under the mouse.
    func testDoubleClickOnTheRedButtonCopiesNothing() async throws {
        listed = [stranger]
        try await click(killAll)
        try await doubleClick(CGPoint(x: copy.x, y: 342))
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(texts.first, "$ killall caffeinate")
        XCTAssertNil(pasteboard.string(forType: .string))
    }

    func testButtonsOfTheCard() async throws {
        listed = [stranger]
        try await click(killAll)
        try await press("Cancel")
        try await pause()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(brew.log, [])

        try await click(killAll)
        try await press("Kill all")
        try await pause()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(texts, ["$ killall caffeinate"])
    }

    func testClosingTheWindowCancelsKillAll() async throws {
        listed = [stranger]
        try await click(killAll)
        XCTAssertNotNil(brew.killAllWarning)
        window.contentView = nil
        try await pause()
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(brew.log, [])
    }

    // MARK: A press held while the button changes

    func testStopHeldOverTheExitStartsNothing() async throws {
        brew.start()
        try await pause()
        try await send(.leftMouseDown, at: left)
        kill(try XCTUnwrap(brew.run?.pid), SIGTERM)
        for _ in 0..<100 where brew.isRunning { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(brew.isRunning)
        try await pause()
        let before = brew.log
        try await send(.leftMouseUp, at: left)
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(brew.log, before)
    }

    func testStartHeldOverAStartStopsNothing() async throws {
        try await hold(left) { self.brew.start() }
        XCTAssertTrue(brew.isRunning)
    }

    func testDisplayOffHeldOverAChangeRestartsNothing() async throws {
        brew.start()
        let pid = brew.run?.pid
        try await pause()
        try await hold(right) { self.brew.settings.diskSleep = false }
        XCTAssertEqual(brew.run?.pid, pid)
    }

    func testRestartHeldOverAChangeBackLeavesTheDisplayOn() async throws {
        brew.start()
        brew.settings.diskSleep = false
        try await pause()
        try await hold(right) { self.brew.settings.diskSleep = true }
    }

    // MARK: A double click that ends on another button

    func testStartWorksAfterADoubleClickDraggedOntoIt() async throws {
        try await doubleClick(tile, releasedAt: left)
        XCTAssertFalse(brew.isRunning)
        try await click(left)
        XCTAssertTrue(brew.isRunning)
    }

    func testStopWorksAfterADoubleClickDraggedOntoIt() async throws {
        brew.start()
        try await pause()
        try await doubleClick(tile, releasedAt: left)
        XCTAssertTrue(brew.isRunning)
        try await click(left)
        XCTAssertFalse(brew.isRunning)
    }

    /// The other way round: the second press is on Start, which has become Stop, and the release is on the tile.
    func testTileWorksAfterADoubleClickDraggedOntoIt() async throws {
        try await doubleClick(left, releasedAt: tile)
        XCTAssertTrue(brew.isRunning)
        let idleSleep = brew.settings.idleSleep
        try await click(tile)
        XCTAssertNotEqual(brew.settings.idleSleep, idleSleep)
    }

    // MARK: Copy

    func testCopyButtonCopiesTheCommandWithoutTheWatchedPID() async throws {
        for command in ["caffeinate -ims & pmset displaysleepnow", "caffeinate -dims &"] {
            try await send(.leftMouseDown, at: copy)
            try await send(.leftMouseUp, at: copy)
            XCTAssertEqual(pasteboard.string(forType: .string), command)
            brew.start()
            brew.settings.display = .keepOn
            try await pause()
        }
    }

    // MARK: Accessibility

    /// The last mouse event stays the app's current event until the next one, and it says "double click".
    func testAccessibilityPressWorksAfterADoubleClick() async throws {
        try await doubleClick(tile)
        try await press("Start")
        try await pause()
        XCTAssertTrue(brew.isRunning)
        try await doubleClick(tile)
        try await press("Stop")
        try await pause()
        XCTAssertFalse(brew.isRunning)
    }

    // MARK: Helpers

    private let stranger = CaffeinateProcess(
        pid: 48107, parentPID: 1, userID: getuid(), path: "/usr/bin/caffeinate", arguments: ["caffeinate", "-i", "-t", "300"],
        startedAt: 0)

    private var texts: [String] { brew.log.map(\.text) }

    /// Enough for the window to redraw.
    private func pause() async throws { try await Task.sleep(for: .milliseconds(200)) }

    /// Presses, lets the buttons change, releases, and checks that the release did nothing.
    private func hold(_ point: CGPoint, while change: () -> Void) async throws {
        try await send(.leftMouseDown, at: point)
        change()
        try await pause()
        let before = brew.log
        try await send(.leftMouseUp, at: point)
        XCTAssertEqual(brew.log, before)
    }

    private func click(_ point: CGPoint) async throws {
        try await send(.leftMouseDown, at: point)
        try await send(.leftMouseUp, at: point)
    }

    /// `end` is where the second press is released, if not where it began.
    private func doubleClick(_ point: CGPoint, releasedAt end: CGPoint? = nil) async throws {
        try await click(point)
        try await send(.leftMouseDown, at: point, clickCount: 2)
        try await send(.leftMouseUp, at: end ?? point, clickCount: 2)
    }

    private func send(_ type: NSEvent.EventType, at point: CGPoint, clickCount: Int = 1) async throws {
        // Window coordinates start at the bottom.
        let location = CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
        NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1)), atStart: false)
        try await Task.sleep(for: .milliseconds(100))
    }

    /// What macOS calls when VoiceOver or Voice Control presses a button. `AXUIElementPerformAction` would be closer to them,
    /// but from inside the app it clears the current event, and that hides the bug this is for.
    private func press(_ label: String) async throws {
        func find(_ element: NSObject) -> NSObject? {
            func value(_ name: String) -> Any? { element.responds(to: Selector((name))) ? element.value(forKey: name) : nil }
            if value("accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
               [value("accessibilityLabel"), value("accessibilityTitle")].contains(where: { $0 as? String == label }) {
                return element
            }
            return (value("accessibilityChildren") as? [NSObject] ?? []).lazy.compactMap(find).first
        }
        // SwiftUI describes its views only after an accessibility client has asked, so this asks. The answer doesn't matter.
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        for _ in 0..<50 {
            if let button = find(try XCTUnwrap(window.contentView)) {
                button.perform(#selector(NSAccessibilityProtocol.accessibilityPerformPress))
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("No button \(label)")
    }
}
