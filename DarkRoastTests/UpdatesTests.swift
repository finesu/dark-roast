import AppKit
import SwiftUI
import XCTest
@testable import DarkRoast

/// Sparkle's place in the tests. No network, and nothing is saved.
@MainActor
final class EngineStandIn: UpdateEngine {
    var checksAutomatically: Bool { didSet { onChange?() } }
    var downloadsAutomatically: Bool { didSet { onChange?() } }
    var canCheck = false { didSet { onChange?() } }
    var onChange: (() -> Void)?
    var startError: Error?
    private(set) var checks = 0

    init(checks: Bool = true, downloads: Bool = true) {
        checksAutomatically = checks
        downloadsAutomatically = downloads
    }

    func start() throws {
        if let startError { throw startError }
        canCheck = true
    }

    func check() { checks += 1 }
}

@MainActor
final class UpdatesTests: XCTestCase {
    func testChoiceSwitchesBothSettingsOn() {
        // Sparkle can remember "don't download" from its own window while checks are off.
        let engine = EngineStandIn(checks: false, downloads: false)
        let updates = Updates(engine: engine)
        XCTAssertFalse(updates.isOn)

        updates.isOn = true
        XCTAssertTrue(updates.isOn)
        XCTAssertTrue(engine.checksAutomatically)
        XCTAssertTrue(engine.downloadsAutomatically)
    }

    func testChoiceSwitchesChecksOff() {
        let engine = EngineStandIn()
        let updates = Updates(engine: engine)
        XCTAssertTrue(updates.isOn)

        updates.isOn = false
        XCTAssertFalse(updates.isOn)
        XCTAssertFalse(engine.checksAutomatically)
    }

    func testUntickingDownloadsInSparklesWindowSwitchesTheChoiceOff() {
        let engine = EngineStandIn()
        let updates = Updates(engine: engine)

        engine.downloadsAutomatically = false
        XCTAssertFalse(updates.isOn)
        XCTAssertFalse(engine.checksAutomatically)
    }

    func testSettingsThatDisagreeAtLaunchSwitchTheChoiceOff() {
        let engine = EngineStandIn(checks: true, downloads: false)
        let updates = Updates(engine: engine)
        XCTAssertFalse(updates.isOn)
        XCTAssertFalse(engine.checksAutomatically)
    }

    func testManualCheckWorksWithTheChoiceOff() {
        let engine = EngineStandIn(checks: false)
        let updates = Updates(engine: engine)
        XCTAssertFalse(updates.canCheck)

        updates.start()
        XCTAssertTrue(updates.canCheck)
        updates.check()
        XCTAssertEqual(engine.checks, 1)
        XCTAssertFalse(updates.isOn)

        engine.canCheck = false
        XCTAssertFalse(updates.canCheck, "Sparkle is busy")
    }

    /// A build without the public key.
    func testFailedStartLeavesTheMenuItemDisabled() {
        let engine = EngineStandIn()
        engine.startError = CocoaError(.featureUnsupported)
        let updates = Updates(engine: engine)
        updates.start()
        XCTAssertFalse(updates.canCheck)
        XCTAssertTrue(updates.isOn)
    }

    /// The menu of the running app. The item is disabled, because the updater doesn't start during tests.
    func testMenuItemIsUnderAboutAndTheUpdaterIsNotStarted() throws {
        let menu = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu)
        menu.update()
        XCTAssertEqual(menu.items.prefix(3).map(\.title), ["About Dark Roast", "Check for Updates…", ""])
        XCTAssertTrue(menu.items[2].isSeparatorItem)
        XCTAssertTrue(menu.items[0].isEnabled)
        XCTAssertFalse(menu.items[1].isEnabled)
    }

    /// Clicks the second line, far from the box: all of the label has to work.
    func testClickOnTheLabelSwitchesTheChoice() async throws {
        let updates = Updates(engine: EngineStandIn())
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: CheckboxProbe(updates: updates))
        window.contentView = view
        window.setContentSize(view.fittingSize)
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(200))

        for expected in [false, true] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: view.bounds.maxX - 8, y: 8), modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(updates.isOn, expected)
        }
    }
}

private struct CheckboxProbe: View {
    @Bindable var updates: Updates

    var body: some View {
        Toggle(isOn: $updates.isOn) {
            VStack(alignment: .leading) {
                Text("Check for updates")
                Text("New versions download automatically")
            }
        }
        .toggleStyle(CheckboxStyle(theme: .light))
    }
}
