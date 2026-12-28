import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Where the window can be dragged, and which cursor each place gets. The user's own mouse is not touched:
/// the presses are posted to the app, and the window is told where the mouse is.
@MainActor
final class PointerTests: XCTestCase {
    private static let killAll = CGPoint(x: 285, y: 285)
    private static let start = CGPoint(x: 70, y: 285)
    private static let hours = CGPoint(x: 300, y: 187)
    /// The part of the hours segment beside the narrow text field.
    private static let besideHours = CGPoint(x: 272, y: 187)

    private static let emptySpots: [String: CGPoint] = [
        "mug": CGPoint(x: 40, y: 34), "title": CGPoint(x: 140, y: 25), "summary": CGPoint(x: 140, y: 48),
        "beside the title": CGPoint(x: 325, y: 30), "margin": CGPoint(x: 5, y: 200),
        "between tiles": CGPoint(x: 117, y: 100), "Display label": CGPoint(x: 30, y: 150),
        "Time label": CGPoint(x: 30, y: 187), "hint": CGPoint(x: 60, y: 222),
        "terminal header": CGPoint(x: 170, y: 330), "below the command": CGPoint(x: 170, y: 425),
        "rim of the Display track": CGPoint(x: 200, y: 141), "rim of the Time track": CGPoint(x: 75, y: 187),
    ]
    private static let command = CGPoint(x: 60, y: 355)
    private static let lid = CGPoint(x: 100, y: 242)
    private static let buttons: [String: CGPoint] = [
        "-i": CGPoint(x: 60, y: 100), "-m": CGPoint(x: 170, y: 100), "-s": CGPoint(x: 280, y: 100),
        "Off now": CGPoint(x: 110, y: 150), "Auto": CGPoint(x: 290, y: 150),
        "No limit": CGPoint(x: 105, y: 187), "5 h": CGPoint(x: 230, y: 187),
        "Start": start, "Kill all": killAll,
        "Terminal": CGPoint(x: 50, y: 330), "Copy command": CGPoint(x: 268, y: 330),
    ]

    private var listed: [CaffeinateProcess] = []
    private var brew: Brew!
    private var pasteboard: NSPasteboard!
    private var window: PointerWindow!

    override func setUp() async throws {
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in listed }, terminate: { _ in .sent })
        pasteboard = .withUniqueName()
        try await showContent()
    }

    override func tearDown() async throws {
        brew.stopBeforeQuit()
        window.close()
        pasteboard.releaseGlobally()
        NSCursor.arrow.set()
    }

    // MARK: Dragging

    func testEmptySpotsMoveTheWindow() async throws {
        for (name, point) in Self.emptySpots {
            let drags = try await drags(at: point)
            XCTAssertEqual(drags, 1, name)
        }
    }

    func testControlsDontMoveTheWindow() async throws {
        let command = try await drags(at: Self.command)
        XCTAssertEqual(command, 0, "the command in the terminal")
        // Kill all finds nothing here, so no card opens.
        for (name, point) in Self.buttons {
            let drags = try await drags(at: point)
            XCTAssertEqual(drags, 0, name)
        }
        for point in [Self.hours, Self.hours, Self.besideHours] {
            let drags = try await drags(at: point)
            XCTAssertEqual(drags, 0, "hours, also while typing")
        }
    }

    func testCardMovesTheWindowOnlyByItsText() async throws {
        try await openCard()
        let text = try await drags(at: CGPoint(x: 60, y: 290))
        XCTAssertEqual(text, 1)
        let cancel = try await drags(at: CGPoint(x: 90, y: 357))
        XCTAssertEqual(cancel, 0)
        XCTAssertNil(brew.killAllWarning, "The press was on Cancel")
    }

    /// While it runs, the last line of the terminal is a `$` without a command.
    func testTerminalWithoutACommandMovesTheWindow() async throws {
        brew.start()
        try await pause()
        try await checkTerminalWithoutACommand()
    }

    /// Expanding makes a new view for the command, and that one never had any.
    func testTerminalExpandedWhileRunningMovesTheWindow() async throws {
        brew.start()
        try await pause()
        for _ in 1...2 { _ = try await drags(at: Self.buttons["Terminal"]!) }
        try await pause()
        try await checkTerminalWithoutACommand()
    }

    func testTerminalOfAWindowOpenedWhileRunningMovesIt() async throws {
        brew.start()
        window.close()
        try await showContent()
        try await checkTerminalWithoutACommand()
    }

    func testLidLineMovesTheWindow() async throws {
        try XCTSkipUnless(Lid.exists, "No lid, no line")
        let drags = try await drags(at: Self.lid)
        XCTAssertEqual(drags, 1)
    }

    /// VoiceOver reads what is under the mouse.
    func testTextsStayReadableForVoiceOver() async throws {
        // SwiftUI describes its views only after an accessibility client has asked. The answer doesn't matter.
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        try await pause()
        XCTAssertEqual(try accessible("accessibilityLabel", at: CGPoint(x: 140, y: 25)), "Ready to brew")
        XCTAssertEqual(try accessible("accessibilityValue", at: CGPoint(x: 140, y: 48)), "Your Mac can sleep as usual")
        XCTAssertNotNil(try accessible("accessibilityValue", at: CGPoint(x: 60, y: 222)), "The hint")
        if Lid.exists {
            XCTAssertEqual(
                try accessible("accessibilityHelp", at: Self.lid), "Closing it usually puts your Mac to sleep")
        }
    }

    // MARK: When macOS doesn't take the drag

    /// The stand-in for `performDrag` does nothing, like macOS when it refuses.
    func testWindowFollowsTheMouseWhenMacOSRefuses() async throws {
        let start = window.frame.origin
        try await hold(at: CGPoint(x: 140, y: 25))
        try await moveMouse(x: 2, y: -2)
        XCTAssertEqual(window.frame.origin, start, "Only a shaky click")
        try await moveMouse(x: 38, y: 42)
        XCTAssertEqual(window.frame.origin, CGPoint(x: start.x + 40, y: start.y + 40))
        try await moveMouse(x: -39, y: -40)
        XCTAssertEqual(window.frame.origin, CGPoint(x: start.x + 1, y: start.y), "Back near the start it still follows")
        try await send(.leftMouseUp)
        try await moveMouse(x: 50, y: 50)
        XCTAssertEqual(window.frame.origin, CGPoint(x: start.x + 1, y: start.y), "The button is up")
    }

    func testWindowIsLeftToMacOSWhenItTakesTheDrag() async throws {
        let start = window.frame.origin
        try await hold(at: CGPoint(x: 140, y: 25))
        NotificationCenter.default.post(name: NSWindow.willMoveNotification, object: window)
        try await moveMouse(x: 40, y: 40)
        XCTAssertEqual(window.frame.origin, start)
        try await send(.leftMouseUp)

        // The next drag begins anew.
        try await hold(at: CGPoint(x: 140, y: 25))
        try await moveMouse(x: 40, y: 40)
        XCTAssertEqual(window.frame.origin, CGPoint(x: start.x + 40, y: start.y + 40))
        try await send(.leftMouseUp)
    }

    func testWindowStaysWhenTheMouseLeavesAControl() async throws {
        let start = window.frame.origin
        for point in [Self.buttons["-i"]!, Self.command, Self.hours] {
            try await hold(at: point)
            try await moveMouse(x: 40, y: 40)
            try await send(.leftMouseUp)
            XCTAssertEqual(window.frame.origin, start, "\(point)")
        }
    }

    func testWindowStaysBelowTheMenuBar() async throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        window.setFrameOrigin(CGPoint(x: screen.frame.minX + 50, y: screen.visibleFrame.maxY - window.frame.height - 10))
        try await hold(at: CGPoint(x: 140, y: 25))
        try await moveMouse(x: 0, y: 30)
        XCTAssertEqual(window.frame.maxY, screen.visibleFrame.maxY)
        try await send(.leftMouseUp)
    }

    // MARK: Cursors

    func testCursors() {
        for (name, point) in Self.emptySpots { XCTAssertEqual(cursor(at: point), .arrow, name) }
        for (name, point) in Self.buttons { XCTAssertEqual(cursor(at: point), .pointingHand, name) }
        XCTAssertEqual(cursor(at: Self.hours), .iBeam)
        XCTAssertEqual(cursor(at: Self.besideHours), .iBeam)
        XCTAssertEqual(cursor(at: Self.command), .iBeam)
    }

    func testHoursKeepTheIBeamWhileTyping() async throws {
        _ = try await drags(at: Self.hours)
        XCTAssertTrue(window.firstResponder is NSTextView)
        XCTAssertEqual(cursor(at: Self.hours), .iBeam)
        XCTAssertEqual(cursor(at: Self.besideHours), .iBeam)
    }

    /// The mouse stays where it is while the card takes the place of the buttons and gives it back.
    func testCursorChangesWithTheCard() async throws {
        XCTAssertEqual(cursor(at: Self.killAll), .pointingHand)
        try await openCard()
        XCTAssertEqual(cursor(at: Self.killAll), .arrow)
        XCTAssertEqual(cursor(at: CGPoint(x: 90, y: 357)), .pointingHand)
        brew.cancelKillAll()
        try await pause()
        XCTAssertEqual(cursor(at: Self.killAll), .pointingHand)
    }

    func testStopHasTheHandLikeStart() async throws {
        XCTAssertEqual(cursor(at: Self.start), .pointingHand)
        let before = window.refreshes
        brew.start()
        try await pause()
        XCTAssertGreaterThan(window.refreshes, before, "AppKit has to hear that the controls have moved")
        XCTAssertEqual(cursor(at: Self.start), .pointingHand)
    }

    /// The button is switched off and on again under a mouse that stays where it is.
    func testDisabledButtonHasTheArrowAndDoesntMoveTheWindow() async throws {
        let center = CGPoint(x: 100, y: 50)
        let state = ButtonState()
        window.close()
        try await show(TestButton(state: state), width: 200, height: 100)
        for isDisabled in [false, true, false] {
            state.isDisabled = isDisabled
            try await pause()
            XCTAssertEqual(cursor(at: center), isDisabled ? .arrow : .pointingHand)
            let onButton = try await drags(at: center)
            XCTAssertEqual(onButton, 0)
            let above = try await drags(at: CGPoint(x: 100, y: 10))
            XCTAssertEqual(above, 1)
        }
    }

    // MARK: About

    /// The link is not pressed, because that opens the browser.
    func testAbout() async throws {
        window.close()
        let size = NSHostingController(rootView: AboutView()).view.fittingSize
        try await show(AboutView(), width: size.width, height: size.height)
        for y in [92.0, 171, 195, 230, size.height - 40, size.height - 8] {
            let drags = try await drags(at: CGPoint(x: 150, y: y))
            XCTAssertEqual(drags, 1, "\(y)")
            XCTAssertEqual(cursor(at: CGPoint(x: 150, y: y)), .arrow, "\(y)")
        }
        let hands = stride(from: 0, to: size.height, by: 2).filter { cursor(at: CGPoint(x: 150, y: $0)) == .pointingHand }
        XCTAssertFalse(hands.isEmpty, "The link")
        XCTAssertLessThan(hands.count, 15, "Only the link")
    }

    // MARK: Helpers

    private func showContent() async throws {
        try await show(ContentView(brew: brew, power: PowerSource(), pasteboard: pasteboard), width: 340, height: 453)
    }

    private func checkTerminalWithoutACommand() async throws {
        for y in stride(from: 350.0, through: 430, by: 10) {
            let point = CGPoint(x: 170, y: y)
            let drags = try await drags(at: point)
            XCTAssertEqual(drags, 1, "\(y)")
            XCTAssertEqual(cursor(at: point), .arrow, "\(y)")
        }
    }

    private func show(_ view: some View, width: CGFloat, height: CGFloat) async throws {
        window = PointerWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.orderBack(nil)
        try await pause()
    }

    private func openCard() async throws {
        listed = [CaffeinateProcess(
            pid: 48107, parentPID: 1, userID: getuid(), arguments: ["caffeinate", "-i", "-t", "300"], startedAt: 0)]
        brew.killAll()
        try await pause()
        XCTAssertNotNil(brew.killAllWarning)
    }

    /// Window coordinates start at the bottom.
    private func location(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
    }

    private func accessible(_ attribute: String, at point: CGPoint) throws -> String? {
        let element = window.accessibilityHitTest(window.convertPoint(toScreen: location(point)))
        return try XCTUnwrap(element as? NSObject).value(forKey: attribute) as? String
    }

    /// What AppKit does in a key window after its views have changed: it collects the cursor areas again
    /// and sets the cursor for the place where the mouse is.
    private func cursor(at point: CGPoint) -> NSCursor {
        window.mouse = location(point)
        window.resetCursorRects()
        return .current
    }

    private func hold(at point: CGPoint) async throws {
        window.mouse = location(point)
        try await send(.leftMouseDown)
    }

    /// Moves the pretended mouse on the screen. The window may have moved meanwhile, so its own coordinates won't do.
    private func moveMouse(x: CGFloat, y: CGFloat) async throws {
        let old = window.frame.origin
        window.mouse.x += x
        window.mouse.y += y
        try await send(.leftMouseDragged)
        window.mouse.x -= window.frame.origin.x - old.x
        window.mouse.y -= window.frame.origin.y - old.y
    }

    private func send(_ type: NSEvent.EventType) async throws {
        NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: window.mouse, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
        try await Task.sleep(for: .milliseconds(100))
    }

    /// Presses and releases there, and counts how often that began to move the window.
    private func drags(at point: CGPoint) async throws -> Int {
        let before = window.drags
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location(point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
            try await Task.sleep(for: .milliseconds(100))
        }
        return window.drags - before
    }

    /// Enough for the window to redraw.
    private func pause() async throws { try await Task.sleep(for: .milliseconds(200)) }
}

@Observable private final class ButtonState { var isDisabled = false }

/// No button of the app is ever disabled, so this one stands in for them.
private struct TestButton: View {
    let state: ButtonState

    var body: some View {
        Button("Test") {}
            .buttonStyle(BoxButtonStyle(fill: .gray, text: .black, border: .clear, isWide: true))
            .disabled(state.isDisabled)
            .frame(width: 200, height: 100)
            .movesWindow()
    }
}

/// Counts the drags and doesn't move. Cursors work only in a key window, and being one for real
/// would take the keyboard from the user.
private final class PointerWindow: NSWindow {
    var mouse = CGPoint.zero
    private(set) var drags = 0
    /// How often the view with the cursors asked AppKit to collect them again.
    private(set) var refreshes = 0

    override var mouseLocationOutsideOfEventStream: NSPoint { mouse }
    override var isKeyWindow: Bool { true }
    override func performDrag(with event: NSEvent) { drags += 1 }
    override func invalidateCursorRects(for view: NSView) {
        if view is WindowDrag.Area { refreshes += 1 }
        super.invalidateCursorRects(for: view)
    }
}
