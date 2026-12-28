import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// The hint card beside a real window. The user's mouse is not touched: the window is told where it is.
@MainActor
final class HintCardTests: XCTestCase {
    private static let places: [(ControlHint, CGPoint)] = [
        (.idleSleep, CGPoint(x: 60, y: 100)), (.diskSleep, CGPoint(x: 170, y: 100)), (.systemSleep, CGPoint(x: 280, y: 100)),
        (.offNow, CGPoint(x: 110, y: 150)), (.keepOn, CGPoint(x: 200, y: 150)), (.auto, CGPoint(x: 290, y: 150)),
        (.noLimit, CGPoint(x: 105, y: 187)), (.oneHour, CGPoint(x: 168, y: 187)), (.fiveHours, CGPoint(x: 230, y: 187)),
        (.hours, CGPoint(x: 290, y: 187)), (.start, start), (.killAll, killAll), (.copyCommand, CGPoint(x: 268, y: 330)),
        (.feedback, CGPoint(x: 170, y: 450)),
    ]
    private static let start = CGPoint(x: 70, y: 285)
    private static let right = CGPoint(x: 190, y: 285)
    private static let killAll = CGPoint(x: 285, y: 285)
    private static let empty = CGPoint(x: 170, y: 25)

    private var listed: [CaffeinateProcess] = []
    private var brew: Brew!
    private var window: HoverWindow!

    override func setUp() async throws {
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in listed }, terminate: { _ in .sent }, play: { _ in })
        window = HoverWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 475), styleMask: [.titled, .miniaturizable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource(), haptic: {}))
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        window.setFrameOrigin(CGPoint(x: screen.minX + 100, y: screen.minY + 100))
        window.orderBack(nil)
        try await pause()
    }

    override func tearDown() async throws {
        brew.stopBeforeQuit()
        window.close()
    }

    // MARK: Hovering

    func testEachControlHasItsCard() async throws {
        try await open(Self.places[0].1)
        var places = Self.places
        if Lid.exists { places.append((.lid, CGPoint(x: 100, y: 242))) }
        for (hint, point) in places {
            hover(point)
            XCTAssertEqual(shown, hint)
        }
        hover(CGPoint(x: 50, y: 330))
        try await pause()
        XCTAssertNil(shown, "The Terminal button has none")
    }

    func testCardIsBesideTheWindowAtTheControl() async throws {
        try await open(Self.start)
        let placement = try XCTUnwrap(panel?.placement)
        XCTAssertEqual(placement.side, .right)
        XCTAssertEqual(placement.card.minX, window.frame.maxX + 12)
        XCTAssertEqual(placement.card.midY, screenY(285), accuracy: 1)
        XCTAssertEqual(placement.card.width, 232)
        XCTAssertGreaterThan(placement.card.height, 50)
        let frame = try XCTUnwrap(panel?.frame)
        XCTAssertEqual(frame.midX, placement.card.midX, accuracy: 0.5)
        XCTAssertEqual(frame.midY, placement.card.midY, accuracy: 1)
    }

    func testOpenCardGlides() async throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is on")
        try await open(Self.places[0].1)
        let from = try XCTUnwrap(panel?.frame.midY)
        hover(Self.start)
        var seen: [CGFloat] = []
        for _ in 0..<40 {
            seen.append(try XCTUnwrap(panel?.frame.midY))
            try await Task.sleep(for: .milliseconds(10))
        }
        let to = screenY(285)
        XCTAssertEqual(try XCTUnwrap(seen.last), to, accuracy: 1)
        XCTAssertTrue(seen.contains { $0 < from - 5 && $0 > to + 5 }, "\(seen)")
        XCTAssertEqual(panel?.alphaValue, 1)
    }

    /// All cards have to fit into the panel, or their edges would be cut off.
    func testCardsFitIntoThePanel() async throws {
        try await open(Self.start)
        let height = try XCTUnwrap(panel?.frame.height)
        for hint in ControlHint.allCases {
            XCTAssertLessThan(HintCard.size(hint).height + 48, height, hint.title)
        }
    }

    func testOneTrackingAreaForTheActiveWindow() throws {
        let area = try XCTUnwrap(tracker.trackingAreas.first)
        XCTAssertEqual(tracker.trackingAreas.count, 1)
        XCTAssertTrue(area.options.isSuperset(of: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]))
    }

    // MARK: Hiding

    func testPressesHideTheCard() async throws {
        try await open(Self.killAll)
        try await click(CGPoint(x: 325, y: 30))
        XCTAssertNil(shown, "A press anywhere in the window")
        for (character, code) in [(" ", UInt16(49)), ("\r", 36), ("\u{1B}", 53)] {
            hover(Self.empty)
            try await open(Self.killAll)
            try await key(character, code: code)
            XCTAssertNil(shown)
            hover(Self.killAll)
            try await pause()
            XCTAssertNil(shown, "The pointer hasn't left")
        }
        hover(Self.empty)
        try await open(Self.killAll)
        try await key("a", code: 0)
        XCTAssertEqual(shown, .killAll, "Other keys leave it")
    }

    func testStartThatBecomesStopShowsNoCard() async throws {
        try await open(Self.start)
        try await click(Self.start)
        XCTAssertTrue(brew.isRunning)
        hover(CGPoint(x: 75, y: 285))
        try await pause()
        XCTAssertNil(shown)
        hover(Self.empty)
        try await open(Self.start)
        XCTAssertEqual(shown, .stop)
        hover(Self.right)
        XCTAssertEqual(shown, .displayOff)
        brew.settings.diskSleep = false
        try await pause()
        XCTAssertEqual(shown, .restart, "Its place was taken, and the pointer is still there")
    }

    func testCardGoesWithTheButtons() async throws {
        try await open(Self.killAll)
        listed = [CaffeinateProcess(pid: 48107, parentPID: 1, userID: getuid(), arguments: nil, startedAt: 0)]
        brew.killAll()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(shown)
        hover(CGPoint(x: 90, y: 350))
        try await pause()
        XCTAssertNil(shown, "The buttons of the warning have none")
    }

    func testHoursFieldShowsNoneWhileTyping() async throws {
        let hours = CGPoint(x: 290, y: 187)
        try await open(hours)
        XCTAssertEqual(shown, .hours)
        try await click(hours)
        XCTAssertTrue(window.firstResponder is NSTextView)
        hover(Self.empty)
        hover(hours)
        try await pause()
        XCTAssertNil(shown)
    }

    func testWindowChangesHideTheCard() async throws {
        let center = NotificationCenter.default
        let changes: [(String, () -> Void)] = [
            ("moved", { self.window.setFrameOrigin(CGPoint(x: self.window.frame.minX + 10, y: self.window.frame.minY)) }),
            ("lost the focus", { center.post(name: NSWindow.didResignKeyNotification, object: self.window) }),
            ("app deactivated", { center.post(name: NSApplication.didResignActiveNotification, object: NSApp) }),
            ("minimized", { center.post(name: NSWindow.willMiniaturizeNotification, object: self.window) }),
            ("closed", { self.window.close() }),
        ]
        for (name, change) in changes {
            hover(Self.empty)
            try await open(Self.start)
            change()
            XCTAssertNil(shown, name)
        }
    }

    func testInactiveWindowShowsNothing() async throws {
        window.isActive = false
        hover(Self.start)
        try await pause()
        XCTAssertNil(shown)
    }

    func testClosedContentTakesTheCardAway() async throws {
        try await open(Self.start)
        let panel = try XCTUnwrap(panel)
        window.contentView = nil
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(panel.isVisible)
    }

    // MARK: The panel

    func testPanelStaysOutOfTheWay() async throws {
        try await open(Self.start)
        let panel = try XCTUnwrap(panel)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertTrue(panel.isExcludedFromWindowsMenu)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertFalse(NSApp.windowsMenu?.items.contains { $0.target === panel } ?? false)

        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        let widths = try XCTUnwrap(windows as? [AXUIElement]).map { element in
            var size: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size)
            var result = CGSize.zero
            if let size { AXValueGetValue(size as! AXValue, .cgSize, &result) }
            return result.width
        }
        XCTAssertTrue(widths.contains(340), "\(widths)")
        XCTAssertFalse(widths.contains(panel.frame.width), "VoiceOver would find the card: \(widths)")
    }

    func testCardFollowsTheAppearanceOfTheWindow() async throws {
        try await open(Self.start)
        for name in [NSAppearance.Name.darkAqua, .aqua] {
            window.appearance = NSAppearance(named: name)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(panel?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]), name)
        }
    }

    // MARK: Helpers

    private var tracker: HintTracker.Area {
        func find(_ view: NSView) -> HintTracker.Area? {
            view as? HintTracker.Area ?? view.subviews.lazy.compactMap(find).first
        }
        return find(window.contentView!)!
    }

    private var lastPanel: HintPanel?
    private var panel: HintPanel? {
        if window.contentView != nil { lastPanel = tracker.panel }
        return lastPanel
    }
    private var shown: ControlHint? { panel?.isVisible == true ? panel?.hint : nil }

    /// Longer than the delay.
    private func pause() async throws { try await Task.sleep(for: .milliseconds(550)) }

    private func open(_ point: CGPoint) async throws {
        hover(point)
        XCTAssertNil(shown, "Not before the delay")
        try await pause()
        XCTAssertNotNil(shown)
    }

    private func location(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
    }

    private func screenY(_ y: Double) -> Double { window.convertPoint(toScreen: location(CGPoint(x: 0, y: y))).y }

    /// Straight to the view: macOS sends these only for the real mouse.
    private func hover(_ point: CGPoint) {
        window.mouse = location(point)
        tracker.mouseMoved(with: NSEvent.mouseEvent(
            with: .mouseMoved, location: location(point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!)
    }

    private func click(_ point: CGPoint) async throws {
        window.mouse = location(point)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location(point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func key(_ characters: String, code: UInt16) async throws {
        NSApp.postEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code)), atStart: false)
        try await Task.sleep(for: .milliseconds(100))
    }
}

/// Active without taking the keyboard from the user, and with a mouse of its own.
private final class HoverWindow: NSWindow {
    var mouse = CGPoint.zero
    var isActive = true
    override var mouseLocationOutsideOfEventStream: NSPoint { mouse }
    override var isKeyWindow: Bool { isActive }
    override func performDrag(with event: NSEvent) {}
}
