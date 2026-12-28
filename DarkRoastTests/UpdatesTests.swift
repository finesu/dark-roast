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

    /// The updater of the running app. Once started, Sparkle is always either able to check or in a session,
    /// also while its first check runs. So this doesn't depend on when the test runs.
    func testUpdaterOfTheRunningAppIsNotStarted() throws {
        // SwiftUI keeps the app's delegate to itself, but About has the same `updates`.
        try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu).performActionForItem(at: 0)
        let about = try XCTUnwrap(NSApp.windows.first { $0.title == "About Dark Roast" })
        defer { about.close() }
        let updates = try XCTUnwrap(about.contentViewController as? NSHostingController<AboutView>).rootView.updates
        let engine = try XCTUnwrap(Mirror(reflecting: updates).descendant("engine") as? SparkleEngine)
        let updater = try XCTUnwrap(Mirror(reflecting: engine).descendant("updater") as? NSObject)
        XCTAssertEqual(updater.value(forKey: "canCheckForUpdates") as? Bool, false)
        XCTAssertEqual(updater.value(forKey: "sessionInProgress") as? Bool, false)
    }

    /// Outside the tests the app does start it. The variable is what tells the app that it is being tested.
    func testLaunchStartsTheUpdaterOnlyOutsideTests() throws {
        let variable = "XCTestConfigurationFilePath"
        let value = try XCTUnwrap(ProcessInfo.processInfo.environment[variable])
        let brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .sent })
        let engine = EngineStandIn()
        let delegate = AppDelegate(brew: brew, updates: Updates(engine: engine))
        let launched = Notification(name: NSApplication.didFinishLaunchingNotification)

        delegate.applicationDidFinishLaunching(launched)
        XCTAssertFalse(engine.canCheck)

        unsetenv(variable)
        defer { setenv(variable, value, 1) }
        delegate.applicationDidFinishLaunching(launched)
        XCTAssertTrue(engine.canCheck)
    }

    func testMenuItemIsUnderAbout() throws {
        let menu = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu)
        // SwiftUI refreshes its items only when the menu opens.
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
        XCTAssertEqual(menu.items.prefix(3).map(\.title), ["About Dark Roast", "Check for Updates…", ""])
        XCTAssertTrue(menu.items[2].isSeparatorItem)
        XCTAssertTrue(menu.items[0].isEnabled)
        XCTAssertFalse(menu.items[1].isEnabled)
    }

    /// Sparkle's settings in the built app. A wrong address or key would cut every installed copy off from updates.
    func testInfoPlistHasSparklesSettings() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertEqual(
            info["SUFeedURL"] as? String, "https://github.com/finesu/dark-roast/releases/latest/download/appcast.xml")
        XCTAssertEqual(info["SUPublicEDKey"] as? String, "DryGmoVB/5qWmyQtwavdpHNYPIgrvTTb8rhlury0dBo=")
        XCTAssertEqual(info["SUVerifyUpdateBeforeExtraction"] as? Bool, true)
        XCTAssertEqual(info["SUEnableSystemProfiling"] as? Bool, false)
        XCTAssertEqual(info["SUEnableAutomaticChecks"] as? Bool, true)
        XCTAssertEqual(info["SUAutomaticallyUpdate"] as? Bool, true)
        XCTAssertNil(info["NSAppTransportSecurity"], "Only https")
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
