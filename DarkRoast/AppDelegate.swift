import AppKit
import SwiftUI

/// The parts of the app's behavior that SwiftUI has no setting for on macOS 14.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Kept here and not in the window, because it has to be stopped on quit even when the window is closed.
    let brew: Brew
    let updates: Updates
    private let isDebugBuild: Bool

    /// The tests only run in Debug, so they pass `isDebugBuild` to see what a Release build does.
    init(brew: Brew, updates: Updates, isDebugBuild: Bool = AppDelegate.isDebugBuild) {
        self.brew = brew
        self.updates = updates
        self.isDebugBuild = isDebugBuild
    }

    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif

    /// The one SwiftUI calls.
    convenience override init() {
        self.init(brew: Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/pmset"),
            listProcesses: CaffeinateProcess.running, terminate: { $0.terminate() }),
            updates: Updates(engine: SparkleEngine()))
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
        window.title = "About Dark Roast"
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
        // A Debug build has the same id, feed and key as the released app, so Sparkle would replace it with a release.
        // The unit tests run inside the app, and Sparkle's first check starts right after launch.
        let isUnderTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if !isDebugBuild && !isUnderTest { updates.start() }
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
