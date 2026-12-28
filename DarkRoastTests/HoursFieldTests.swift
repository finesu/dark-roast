import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Types into the hours field of a real window. Starts no processes, except where a test says so.
@MainActor
final class HoursFieldTests: XCTestCase {
    private let field = CGPoint(x: 290, y: 197)
    /// Its edges: the whole segment is clickable.
    private let fieldEdges = [CGPoint(x: 264, y: 187), CGPoint(x: 318, y: 207)]
    private let oneHour = CGPoint(x: 168, y: 197)
    private let start = CGPoint(x: 70, y: 285)

    /// What Kill all finds.
    private var listed: [CaffeinateProcess] = []
    private var brew: Brew!
    private var window: NSWindow!

    override func setUp() async throws {
        // Its caffeinate exits right away.
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [unowned self] in listed }, terminate: { _ in .gone }, play: { _ in })
        try await open()
    }

    override func tearDown() async throws { window.close() }

    func testWholeSegmentFocusesTheField() async throws {
        for point in fieldEdges + [field] {
            XCTAssertFalse(isTyping)
            try await click(point)
            XCTAssertTrue(isTyping, "\(point)")
            try await key("\u{1B}", code: 53)
        }
        XCTAssertEqual(brew.settings.limit, .none, "Empty, so it changes nothing")
    }

    func testTypingFiltersAndSelects() async throws {
        try await click(field)
        for (text, shown) in [("0", ""), ("a", ""), ("4", "4"), ("x", "4"), ("2", "42"), ("7", "42")] {
            try await type(text)
            XCTAssertEqual(fieldText, shown, "after \(text)")
            XCTAssertEqual(brew.typedHours, Hours(typed: shown))
        }
        XCTAssertEqual(brew.settings.arguments, ["-ims", "-t", "151200"])

        editor?.selectAll(nil)
        editor?.insertText("about 100 h", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await pause()
        XCTAssertEqual(fieldText, "10")
        XCTAssertEqual(brew.typedHours?.count, 10)
    }

    func testReturnAndEscapeEndTyping() async throws {
        for (character, code) in [("\r", UInt16(36)), ("\u{1B}", 53)] {
            try await click(field)
            try await type("6")
            try await key(character, code: code)
            XCTAssertFalse(isTyping)
            XCTAssertEqual(brew.settings.limit, .custom(Hours(typed: "6")!))
            brew.typeHours(nil)
            try await open()
        }
    }

    func testEmptiedFieldGoesBackToThePreset() async throws {
        try await click(oneHour)
        try await click(field)
        try await type("6")
        try await key("\u{7F}", code: 51)
        XCTAssertEqual(fieldText, "")
        XCTAssertNil(brew.typedHours)
        XCTAssertEqual(brew.settings.limit, .oneHour)
    }

    func testPresetKeepsTheNumberAndFocusSelectsItAgain() async throws {
        try await click(field)
        try await type("6")
        try await click(oneHour)
        XCTAssertFalse(isTyping)
        XCTAssertEqual(brew.settings.limit, .oneHour)
        XCTAssertEqual(brew.typedHours?.count, 6)
        // Also in a window opened later.
        try await open()
        XCTAssertEqual(brew.settings.limit, .oneHour)
        try await click(field)
        XCTAssertEqual(fieldText, "6")
        XCTAssertEqual(brew.settings.limit, .custom(Hours(typed: "6")!))
    }

    func testClickOnStartEndsTypingAndStarts() async throws {
        try await click(field)
        try await type("6")
        try await click(start)
        XCTAssertFalse(isTyping)
        XCTAssertEqual(brew.log.first?.text, "$ caffeinate -ims -t 21600 -w \(getpid()) & pmset displaysleepnow")
    }

    /// First it ends typing, as always. Only the next one is for the card.
    func testEscapeWithTheCardOpen() async throws {
        listed = [CaffeinateProcess(pid: 48107, parentPID: 1, userID: getuid(), arguments: nil, startedAt: 0)]
        brew.killAll()
        try await pause()
        try await click(field)
        try await type("6")
        try await key("\u{1B}", code: 53)
        XCTAssertFalse(isTyping)
        XCTAssertNotNil(brew.killAllWarning)
        XCTAssertEqual(brew.typedHours?.count, 6)

        try await key("\u{1B}", code: 53)
        XCTAssertNil(brew.killAllWarning)
        XCTAssertEqual(brew.log, [])
    }

    /// The app's own window, because only that one is opened by SwiftUI.
    func testNoFocusWhenTheWindowOpens() async throws {
        func main() -> NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == AppDelegate.mainWindowID } }
        for _ in 0..<100 where main()?.isVisible != true { try await pause() }
        for _ in 0..<2 {
            let window = try XCTUnwrap(main())
            window.makeKeyAndOrderFront(nil)
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertFalse(window.firstResponder is NSText, "\(String(describing: window.firstResponder))")
            window.close()
            try await pause()
            _ = NSApp.delegate?.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: false)
            for _ in 0..<100 where main()?.isVisible != true { try await pause() }
        }
        XCTAssertFalse(try XCTUnwrap(main()).firstResponder is NSText)
    }

    // MARK: Helpers

    private func open() async throws {
        window?.close()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 453), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource()))
        window.makeKeyAndOrderFront(nil)
        try await pause()
    }

    /// While a text field is in use, the window's first responder is the text view that edits it.
    private var editor: NSTextView? { window.firstResponder as? NSTextView }
    private var isTyping: Bool { editor?.isEditable == true }
    private var fieldText: String? { editor?.string }

    private func pause() async throws { try await Task.sleep(for: .milliseconds(150)) }

    private func click(_ point: CGPoint) async throws {
        let location = CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
            try await pause()
        }
    }

    private func type(_ text: String) async throws { try await key(text, code: 0) }

    /// Straight to the window: the app gives keys only to the window in front, and that may be another app's.
    private func key(_ characters: String, code: UInt16) async throws {
        window.sendEvent(try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code)))
        try await pause()
    }
}
