import AppKit
import SwiftUI

/// The parts of the app's behavior that SwiftUI has no setting for on macOS 14.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Kept here and not in the window, because it has to be stopped on quit even when the window is closed.
    let brew: Brew
    let updates: Updates

    init(brew: Brew, updates: Updates) {
        self.brew = brew
        self.updates = updates
    }

    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif

    /// A Debug build has the same id, feed and key as the released app. With Sparkle it would be replaced by a release,
    /// and its "Check for updates" would change the released app's choice.
    static func updateEngine(isDebugBuild: Bool) -> UpdateEngine {
        isDebugBuild ? DebugEngine() : SparkleEngine()
    }

    /// The unit tests run inside the app.
    static var isUnderTest: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    /// None in the app that the tests run in, so nothing they do there can be heard.
    static func soundPlayer(isUnderTest: Bool) -> SoundPlayer? { isUnderTest ? nil : SoundPlayer() }

    /// The one SwiftUI calls.
    convenience override init() {
        let player = Self.soundPlayer(isUnderTest: Self.isUnderTest)
        self.init(brew: Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/pmset"),
            listProcesses: CaffeinateProcess.running, terminate: { $0.terminate() },
            play: { player?.play($0) }),
            updates: Updates(engine: Self.updateEngine(isDebugBuild: Self.isDebugBuild)))
    }

    static let mainWindowID = "main"

    /// Set when the main window first appears. Only SwiftUI can open its own windows.
    var openMainWindow: (() -> Void)?

    /// Made on first use and then kept, so there is never a second one.
    private lazy var aboutWindow: NSWindow = {
        let content = NSHostingController(rootView: AboutView(updates: updates))
        // The view leaves room for the title bar itself. Without this the room is added twice.
        content.safeAreaRegions = []
        // Without .miniaturizable and .resizable only the red button is active.
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: true)
        window.contentViewController = content
        window.title = String(localized: "About Dark Roast")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        // The window gets the size of its content only later, and center() needs it now.
        window.setContentSize(content.view.fittingSize)
        window.center()
        return window
    }()

    func showAbout() {
        aboutWindow.makeKeyAndOrderFront(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Sparkle's first check starts right after launch.
        if !Self.isUnderTest { updates.start() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        brew.stopBeforeQuit()
    }

    /// The red button closes the window and nothing else. The app stays in the Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// A click on the Dock icon. macOS itself opens a window only when no other one is visible,
    /// so with About open the main window would stay closed.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard let openMainWindow else { return true }
        // Opening a window that is already visible would put it in front of About.
        if !isMainWindowVisible(in: sender) { openMainWindow() }
        return false
    }

    /// SwiftUI gives its window the id from `DarkRoastApp`. A minimized window doesn't count as visible.
    private func isMainWindowVisible(in app: NSApplication) -> Bool {
        app.windows.contains { $0.identifier?.rawValue == Self.mainWindowID && $0.isVisible }
    }
}
