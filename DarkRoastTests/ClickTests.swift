import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Sends real mouse events to the content of a window. `pmset` is a stand-in, so the display never turns off.
@MainActor
final class ClickTests: XCTestCase {
    /// In the right half of Start. After Start the same point belongs to Display off.
    private let onStart = CGPoint(x: 190, y: 285)
    /// The same row, in the left half: Stop while running.
    private let onStop = CGPoint(x: 70, y: 285)

    func testDoubleClicksCountOnce() async throws {
        let brew = Brew(caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/true"))
        defer { brew.stopBeforeQuit() }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 453), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource()))
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))

        try await doubleClick(onStart, in: window)
        let pid = try XCTUnwrap(brew.run?.pid, "The first click has to start it")
        // No second start, no Stop and no Display off.
        XCTAssertEqual(brew.log.map(\.text), ["$ caffeinate -ims -w \(getpid()) & pmset displaysleepnow", "[1] \(pid)"])

        try await doubleClick(onStop, in: window)
        XCTAssertFalse(brew.isRunning)
        XCTAssertEqual(brew.log.count, 4)
    }

    private func doubleClick(_ point: CGPoint, in window: NSWindow) async throws {
        for count in 1...2 {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                // Window coordinates start at the bottom.
                let location = CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
                NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                    with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)), atStart: false)
            }
            // Enough for the buttons to change before the next click.
            try await Task.sleep(for: .milliseconds(200))
        }
    }
}
