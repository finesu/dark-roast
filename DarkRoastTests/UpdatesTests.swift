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

    /// Another copy of the app switches the choice on. Its two settings arrive one after the other.
    func testHalfWrittenChoiceOfAnotherCopyDoesNotSwitchItOff() {
        let engine = EngineStandIn()
        let updates = Updates(engine: engine)
        // The second round is the same again, after this copy has seen both settings on.
        for round in 1...2 {
            engine.downloadsAutomatically = false
            XCTAssertFalse(updates.isOn, "round \(round)")
            XCTAssertFalse(engine.checksAutomatically, "round \(round)")

            engine.checksAutomatically = true
            engine.canCheck.toggle()
            XCTAssertFalse(updates.isOn, "round \(round)")
            XCTAssertEqual(updates.canCheck, engine.canCheck, "round \(round)")
            XCTAssertTrue(engine.checksAutomatically, "round \(round): it belongs to the other copy")

            engine.downloadsAutomatically = true
            XCTAssertTrue(updates.isOn, "round \(round)")
            XCTAssertTrue(engine.checksAutomatically, "round \(round)")
        }
    }

    /// The other copy was killed between its two writes.
    func testChoiceThatStaysHalfWrittenGoesOffAtTheNextLaunch() {
        let engine = EngineStandIn(checks: false, downloads: false)
        let updates = Updates(engine: engine)
        engine.checksAutomatically = true
        XCTAssertFalse(updates.isOn)
        XCTAssertTrue(engine.checksAutomatically)

        XCTAssertFalse(Updates(engine: engine).isOn)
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

    /// The tests themselves are a Debug build.
    func testRunningAppHasNoSparkle() throws {
        let (updates, engine) = try updatesOfTheRunningApp()
        XCTAssertTrue(engine is DebugEngine)
        XCTAssertFalse(updates.canCheck)
    }

    /// They are the released app's settings too.
    func testChoiceInTheRunningAppLeavesTheSavedSettingsAlone() throws {
        let (updates, engine) = try updatesOfTheRunningApp()
        // With Sparkle the lines below would change the user's own settings, so stop here.
        _ = try XCTUnwrap(engine as? DebugEngine)
        let saved = { ["SUEnableAutomaticChecks", "SUAutomaticallyUpdate"].map { UserDefaults.standard.object(forKey: $0) as? Bool } }
        let before = saved()
        XCTAssertTrue(updates.isOn)
        for isOn in [false, true] {
            updates.isOn = isOn
            XCTAssertEqual(updates.isOn, isOn)
            XCTAssertEqual(saved(), before)
        }
    }

    func testOnlyAReleaseBuildHasSparkle() {
        XCTAssertTrue(AppDelegate.isDebugBuild)
        XCTAssertTrue(AppDelegate.updateEngine(isDebugBuild: true) is DebugEngine)
        XCTAssertTrue(AppDelegate.updateEngine(isDebugBuild: false) is SparkleEngine)
    }

    func testDebugBuildCanNeverCheck() {
        let updates = Updates(engine: DebugEngine())
        updates.start()
        updates.check()
        XCTAssertFalse(updates.canCheck)
        XCTAssertTrue(updates.isOn)
    }

    /// Outside the tests the app does start it. The variable is what tells the app that it is being tested.
    func testLaunchStartsTheUpdaterOnlyOutsideTests() throws {
        let variable = "XCTestConfigurationFilePath"
        let value = try XCTUnwrap(ProcessInfo.processInfo.environment[variable])
        let brew = Brew(
            caffeinate: URL(filePath: "/usr/bin/true"), pmset: URL(filePath: "/usr/bin/true"),
            listProcesses: { [] }, terminate: { _ in .sent }, play: { _ in })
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

    /// SwiftUI keeps the app's delegate to itself, but About has the same `updates`.
    private func updatesOfTheRunningApp() throws -> (Updates, UpdateEngine) {
        try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu).performActionForItem(at: 0)
        let about = try XCTUnwrap(NSApp.windows.first { $0.title == "About Dark Roast" })
        defer { about.close() }
        let updates = try XCTUnwrap(about.contentViewController as? NSHostingController<AboutView>).rootView.updates
        return (updates, try XCTUnwrap(Mirror(reflecting: updates).descendant("engine") as? UpdateEngine))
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
        XCTAssertEqual(info["SURequireSignedFeed"] as? Bool, true)
        XCTAssertEqual(info["SURequireFeedBundleIdentifier"] as? Bool, true)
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

/// The choice with the real Sparkle, never started. Its settings go under a made-up bundle id, not to the app's own.
@MainActor
final class SparkleSettingsTests: XCTestCase {
    private static let bundleID = "io.github.finesu.dark-roast.tests"
    private var bundle: Bundle!
    private var window: NSWindow!

    override func setUp() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bundle")
        let contents = url.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": Self.bundleID, "SUEnableAutomaticChecks": true, "SUAutomaticallyUpdate": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
        bundle = try XCTUnwrap(Bundle(url: url))
        XCTAssertEqual(bundle.bundleIdentifier, Self.bundleID)
        UserDefaults.standard.removePersistentDomain(forName: Self.bundleID)
    }

    override func tearDown() async throws {
        window?.close()
        UserDefaults.standard.removePersistentDomain(forName: Self.bundleID)
        try FileManager.default.removeItem(at: bundle.bundleURL)
    }

    func testCheckboxGoesOffAndOnAgain() async throws {
        let updates = Updates(engine: SparkleEngine(bundle: bundle))
        try await clickThrough(updates, others: [])
    }

    /// Both copies of the app have the same settings, and each hears what the other one changes.
    func testCheckboxGoesOffAndOnAgainWhileAnotherCopyIsOpen() async throws {
        let updates = Updates(engine: SparkleEngine(bundle: bundle))
        let other = Updates(engine: SparkleEngine(bundle: bundle))
        try await clickThrough(updates, others: [other])
    }

    func testChoiceIsThereRightAfterARestart() async throws {
        let updates = Updates(engine: SparkleEngine(bundle: bundle))
        XCTAssertTrue(updates.isOn)
        for isOn in [false, true] {
            updates.isOn = isOn
            XCTAssertEqual(Updates(engine: SparkleEngine(bundle: bundle)).isOn, isOn)
        }
    }

    func testLastOfSeveralQuickChangesStays() async throws {
        let updates = Updates(engine: SparkleEngine(bundle: bundle))
        let other = Updates(engine: SparkleEngine(bundle: bundle))
        for changes in [[false, true], [false, true, false], [true, false, true]] {
            for isOn in changes { updates.isOn = isOn }
            XCTAssertEqual(updates.isOn, changes.last)
            try await pause()
            XCTAssertEqual([updates.isOn, other.isOn], [changes.last, changes.last], "\(changes)")
        }
    }

    /// Sparkle's own window has a checkbox for the downloads.
    func testUntickingDownloadsInSparklesWindowSwitchesTheChoiceOff() async throws {
        let engine = SparkleEngine(bundle: bundle)
        let updates = Updates(engine: engine)
        engine.downloadsAutomatically = false
        try await pause()
        XCTAssertFalse(updates.isOn)
        XCTAssertFalse(engine.checksAutomatically)

        updates.isOn = true
        try await pause()
        XCTAssertTrue(updates.isOn)
        XCTAssertTrue(engine.downloadsAutomatically)
    }

    func testUntickingDownloadsInSparklesWindowSwitchesAnotherCopyOffToo() async throws {
        let engine = SparkleEngine(bundle: bundle)
        let updates = Updates(engine: engine)
        let other = Updates(engine: SparkleEngine(bundle: bundle))
        for _ in 1...2 {
            engine.downloadsAutomatically = false
            try await pause()
            XCTAssertEqual([updates.isOn, other.isOn], [false, false])
            XCTAssertFalse(engine.checksAutomatically)

            updates.isOn = true
            try await pause()
            XCTAssertEqual([updates.isOn, other.isOn], [true, true])
        }
    }

    // MARK: Helpers

    /// Off, on, off, on in About, and the same after it was closed and opened again.
    private func clickThrough(_ updates: Updates, others: [Updates]) async throws {
        let content = NSHostingView(rootView: AboutView(updates: updates))
        window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.setContentSize(content.fittingSize)
        for round in 1...2 {
            window.orderBack(nil)
            try await pause()
            for expected in [false, true, false, true] {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    NSApp.postEvent(try XCTUnwrap(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: 100, y: window.contentLayoutRect.height - 317),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)),
                        atStart: false)
                }
                try await pause()
                for copy in [updates] + others { XCTAssertEqual(copy.isOn, expected, "round \(round)") }
            }
            window.close()
        }
    }

    /// Enough for Sparkle to hear about the other copy's change.
    private func pause() async throws { try await Task.sleep(for: .milliseconds(200)) }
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
