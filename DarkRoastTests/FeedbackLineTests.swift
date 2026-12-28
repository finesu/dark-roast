import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// The line under the terminal, in a real window. The clipboard is the test's own.
@MainActor
final class FeedbackLineTests: XCTestCase {
    private let line = CGPoint(x: 170, y: 450)
    private var pasteboard: NSPasteboard!
    private var window: NSWindow!
    private var announced: [String] = []

    override func setUp() async throws {
        let brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .gone }, play: { _ in })
        pasteboard = .withUniqueName()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 475), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ContentView(
            brew: brew, power: PowerSource(), pasteboard: pasteboard, haptic: {},
            announce: { [unowned self] in announced.append($0) }))
        window.orderBack(nil)
        try await Task.sleep(for: .milliseconds(300))
    }

    override func tearDown() async throws {
        window.close()
        pasteboard.releaseGlobally()
    }

    func testClickCopiesTheAddressSaysSoAndGoesBack() async throws {
        let height = try XCTUnwrap(window.contentView).fittingSize.height
        let before = try picture()
        try await click()
        XCTAssertEqual(pasteboard.string(forType: .string), "darkroast@dubenko.me")
        XCTAssertEqual(announced, ["Address copied. Spill the beans."])
        XCTAssertNotEqual(try picture(), before)
        XCTAssertEqual(window.contentView?.fittingSize.height, height, "The window must not jump")
        try await Task.sleep(for: .milliseconds(1900))
        XCTAssertEqual(try picture(), before)
    }

    /// The first click must not end the message of the second one.
    func testSecondClickStartsTheTimeOver() async throws {
        let before = try picture()
        try await click()
        try await Task.sleep(for: .milliseconds(900))
        try await click()
        try await Task.sleep(for: .milliseconds(900))
        XCTAssertNotEqual(try picture(), before)
        XCTAssertEqual(announced.count, 2)
    }

    func testVoiceOverFindsAndPressesIt() async throws {
        // SwiftUI describes its views only after an accessibility client has asked. The answer doesn't matter.
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        try await Task.sleep(for: .milliseconds(400))
        let button = try XCTUnwrap(find(try XCTUnwrap(window.contentView)))
        XCTAssertEqual(button.value(forKey: "accessibilityHelp") as? String, "Copies the email address")
        button.perform(#selector(NSAccessibilityProtocol.accessibilityPerformPress))
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(pasteboard.string(forType: .string), "darkroast@dubenko.me")
        XCTAssertEqual(announced.count, 1)
    }

    // MARK: Helpers

    private func find(_ element: NSObject) -> NSObject? {
        func value(_ name: String) -> Any? { element.responds(to: Selector((name))) ? element.value(forKey: name) : nil }
        if value("accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
           value("accessibilityLabel") as? String == "Feedback and bugs, darkroast@dubenko.me" { return element }
        return (value("accessibilityChildren") as? [NSObject] ?? []).lazy.compactMap(find).first
    }

    /// Only the line, without the parts of the window that move.
    private func picture() throws -> Data {
        let view = try XCTUnwrap(window.contentView)
        let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = Double(image.pixelsHigh) / view.bounds.height
        let part = CGRect(x: 0, y: 441 * scale, width: Double(image.pixelsWide), height: 18 * scale)
        let line = try XCTUnwrap(image.cgImage?.cropping(to: part))
        return try XCTUnwrap(NSBitmapImageRep(cgImage: line).representation(using: .png, properties: [:]))
    }

    private func click() async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: line.x, y: window.contentLayoutRect.height - line.y),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
            try await Task.sleep(for: .milliseconds(100))
        }
    }
}
