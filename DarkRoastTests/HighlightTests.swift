import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Where the plate of the Display and Time rows is, seen in the pixels of a real window.
@MainActor
final class HighlightTests: XCTestCase {
    /// Places in the segments without letters, from left to right.
    private let display = [82.0, 165, 249].map { CGPoint(x: $0, y: 160) }
    private let time = [82.0, 145, 207, 268].map { CGPoint(x: $0, y: 197) }
    private let hours = CGPoint(x: 300, y: 187)
    private let oneHour = CGPoint(x: 168, y: 187)

    private var brew: Brew!
    private var window: NSWindow!

    override func setUp() async throws {
        brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .gone }, play: { _ in })
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 475), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = NSHostingView(rootView: ContentView(brew: brew, power: PowerSource(), haptic: {}))
        window.orderBack(nil)
        try await settle()
    }

    override func tearDown() async throws { window.close() }

    func testPlateIsUnderTheChoice() async throws {
        XCTAssertEqual(try lit(display), [0])
        XCTAssertEqual(try lit(time), [0])
        for (index, mode) in [DisplayMode.offNow, .keepOn, .auto].enumerated() {
            brew.settings.display = mode
            try await settle()
            XCTAssertEqual(try lit(display), [index])
        }
        for (index, limit) in [TimeLimit.none, .oneHour, .fiveHours, .custom(Hours(typed: "6")!)].enumerated() {
            brew.settings.limit = limit
            try await settle()
            XCTAssertEqual(try lit(time), [index])
        }
    }

    /// The empty field is not a choice yet, and still nothing else looks chosen.
    func testPlateGoesToTheHoursFieldAndBack() async throws {
        try await click(oneHour)
        try await click(hours)
        XCTAssertEqual(try lit(time), [3])
        XCTAssertEqual(brew.settings.limit, .oneHour)
        window.makeFirstResponder(nil)
        try await settle()
        XCTAssertEqual(try lit(time), [1])
    }

    /// On its way from the first segment to the last one it is over the middle one for a moment.
    func testPlateSlides() async throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is on")
        brew.settings.display = .auto
        var seen: [[Int]] = []
        for _ in 0..<40 {
            seen.append(try lit(display))
            try await Task.sleep(for: .milliseconds(8))
        }
        XCTAssertTrue(seen.contains([1]), "\(seen)")
        try await settle()
        XCTAssertEqual(try lit(display), [2])
    }

    /// VoiceOver has to hear the real setting.
    func testSelectedTraitStaysWithTheSetting() async throws {
        try await click(oneHour)
        try await click(hours)
        let selected = try await selected()
        XCTAssertEqual(selected, ["Display: Off now", "Time: 1 h"])
    }

    func testReduceMotionDoesntSlide() {
        XCTAssertEqual(Highlight.animation(reduceMotion: true), .easeOut(duration: 0.18))
        XCTAssertEqual(Highlight.animation(reduceMotion: false), .spring(duration: 0.35, bounce: 0.15))
    }

    // MARK: Helpers

    /// Longer than the plate moves.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(600)) }

    /// Which of the places have the plate's white.
    private func lit(_ places: [CGPoint]) throws -> [Int] {
        let view = try XCTUnwrap(window.contentView)
        let image = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let scale = Double(image.pixelsWide) / view.bounds.width
        return try places.indices.filter { index in
            let place = places[index]
            let color = try XCTUnwrap(image.colorAt(x: Int(place.x * scale), y: Int(place.y * scale))?.usingColorSpace(.sRGB))
            return color.blueComponent > 0.97
        }
    }

    private func selected() async throws -> [String] {
        var windows: CFTypeRef?
        AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &windows)
        try await settle()
        func find(_ element: NSObject) -> [String] {
            func value(_ name: String) -> Any? { element.responds(to: Selector((name))) ? element.value(forKey: name) : nil }
            let own = (value("accessibilityLabel") as? String).map { label in
                (label.hasPrefix("Display: ") || label.hasPrefix("Time: ") || label.hasPrefix("Custom"))
                    && element.responds(to: #selector(NSAccessibilityProtocol.isAccessibilitySelected))
                    && element.value(forKey: "isAccessibilitySelected") as? Bool == true ? [label] : []
            } ?? []
            return own + (value("accessibilityChildren") as? [NSObject] ?? []).flatMap(find)
        }
        return find(try XCTUnwrap(window.contentView))
    }

    private func click(_ point: CGPoint) async throws {
        let location = CGPoint(x: point.x, y: window.contentLayoutRect.height - point.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)), atStart: false)
            try await Task.sleep(for: .milliseconds(100))
        }
        try await settle()
    }
}
