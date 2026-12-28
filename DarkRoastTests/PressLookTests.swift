import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// How the buttons look while they are pressed, in a real window with mouse events.
@MainActor
final class PressLookTests: XCTestCase {
    private let left = CGPoint(x: 70, y: 285)
    private let right = CGPoint(x: 190, y: 285)
    private var brew: Brew!
    private var pasteboard: NSPasteboard!
    private var window: NSWindow!
    private var main: PressLook!
    private var second: PressLook!
    private var haptics = 0

    override func setUp() async throws {
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .gone }, play: { _ in })
        pasteboard = .withUniqueName()
        main = PressLook()
        second = PressLook()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 453), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(
            brew: brew, power: PowerSource(), pasteboard: pasteboard, haptic: { [unowned self] in haptics += 1 },
            mainLook: main, secondLook: second))
        window.orderBack(nil)
        try await pause()
    }

    override func tearDown() async throws {
        brew.stopBeforeQuit()
        window.close()
        pasteboard.releaseGlobally()
    }

    // MARK: The look alone

    func testComesBackALittleAfterTheRelease() async throws {
        let look = PressLook()
        look.released()
        XCTAssertFalse(look.isDown)
        look.pressed()
        XCTAssertTrue(look.isDown, "At once")
        look.released()
        XCTAssertTrue(look.isDown, "A tap would be too short to see")
        try await pause()
        XCTAssertFalse(look.isDown)
    }

    func testNewPressIsNotEndedByTheOldRelease() async throws {
        let look = PressLook()
        look.pressed()
        look.released()
        look.pressed()
        try await pause()
        XCTAssertTrue(look.isDown)
        look.released()
        look.released()
        try await pause()
        XCTAssertFalse(look.isDown)
    }

    func testReduceMotionGivesNoScale() {
        XCTAssertEqual(PressLook.scale(isDown: true, smallest: 0.97, reduceMotion: false), 0.97)
        XCTAssertEqual(PressLook.scale(isDown: true, smallest: 0.97, reduceMotion: true), 1)
        XCTAssertEqual(PressLook.scale(isDown: false, smallest: 0.97, reduceMotion: false), 1)
    }

    // MARK: Start and Stop

    /// Start is gone after the release, so Stop has to take the look over and come back up.
    func testStartHandsTheLookOverToStop() async throws {
        for isStart in [true, false] {
            try send(.leftMouseDown, at: left)
            try await pause()
            XCTAssertTrue(main.isDown)
            try send(.leftMouseUp, at: left)
            for _ in 0..<100 where brew.isRunning != isStart { try await Task.sleep(for: .milliseconds(2)) }
            XCTAssertEqual(brew.isRunning, isStart)
            if isStart { XCTAssertTrue(main.isDown, "Still down when Stop appears") }
            try await pause()
            XCTAssertFalse(main.isDown)
        }
        XCTAssertEqual(haptics, 2)
    }

    /// The press is posted together with its release, as a tap is.
    func testTapIsSeen() async throws {
        try send(.leftMouseDown, at: left)
        try send(.leftMouseUp, at: left)
        var wasDown = false
        for _ in 0..<100 {
            wasDown = wasDown || main.isDown
            try await Task.sleep(for: .milliseconds(3))
        }
        XCTAssertTrue(brew.isRunning)
        XCTAssertTrue(wasDown)
        XCTAssertFalse(main.isDown)
    }

    func testReleaseOutsideTheButtonLetsGo() async throws {
        try send(.leftMouseDown, at: left)
        try await pause()
        try send(.leftMouseUp, at: CGPoint(x: 60, y: 222))
        try await pause()
        XCTAssertFalse(main.isDown)
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(haptics, 0)
    }

    // MARK: The button changes while it is held

    func testStartThatBecomesStopDoesntStick() async throws {
        try send(.leftMouseDown, at: left)
        try await pause()
        XCTAssertTrue(main.isDown)
        brew.start()
        try await pause()
        XCTAssertFalse(main.isDown)
        try send(.leftMouseUp, at: left)
        try await pause()
        XCTAssertFalse(main.isDown)
        XCTAssertTrue(brew.isRunning)
    }

    func testRestartThatGoesAwayDoesntStick() async throws {
        brew.start()
        brew.settings.diskSleep = false
        try await pause()
        try send(.leftMouseDown, at: right)
        try await pause()
        XCTAssertTrue(second.isDown)
        brew.settings.diskSleep = true
        try await pause()
        XCTAssertFalse(second.isDown)
        try send(.leftMouseUp, at: right)
    }

    func testClosedWindowDoesntStick() async throws {
        try send(.leftMouseDown, at: left)
        try await pause()
        XCTAssertTrue(main.isDown)
        window.contentView = nil
        try await pause()
        XCTAssertFalse(main.isDown)
    }

    // MARK: The edge

    /// The button shrinks away from the mouse here, and the release still has to count. On macOS 27 it does
    /// wherever the content shape is, so this only watches that it stays so.
    func testPressAtTheVeryEdgeCounts() async throws {
        try await hold(CGPoint(x: 16.5, y: 285))
        XCTAssertTrue(brew.isRunning, "Start")
        try await hold(CGPoint(x: 16.5, y: 100))
        XCTAssertFalse(brew.settings.idleSleep, "The -i tile")
        brew.settings.display = .auto
        try await hold(CGPoint(x: 76.5, y: 150))
        XCTAssertEqual(brew.settings.display, .offNow, "The first segment")
    }

    /// As in a quick second press, before the button has come back up.
    func testPressAtTheEdgeOfAShrunkButtonCounts() async throws {
        main.pressed()
        try await pause()
        try await hold(CGPoint(x: 16.5, y: 285))
        XCTAssertTrue(brew.isRunning)
    }

    // MARK: Helpers

    /// Longer than the look stays down after a release.
    private func pause() async throws { try await Task.sleep(for: .milliseconds(200)) }

    /// Long enough for the button to have shrunk.
    private func hold(_ point: CGPoint) async throws {
        try send(.leftMouseDown, at: point)
        try await pause()
        try send(.leftMouseUp, at: point)
        try await pause()
    }

    private func send(_ type: NSEvent.EventType, at point: CGPoint) throws {
        // Window coordinates start at the bottom.
        let location = CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
        NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
    }
}
