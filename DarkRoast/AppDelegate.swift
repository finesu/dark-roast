import AppKit
import SwiftUI

/// The parts of the app's behavior that SwiftUI has no setting for on macOS 14.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Kept here and not in the window, because it has to be stopped on quit even when the window is closed.
    let brew: Brew

    init(brew: Brew) {
        self.brew = brew
    }

    /// The one SwiftUI calls.
    convenience override init() {
        self.init(brew: Brew(
            caffeinate: URL(filePath: "/usr/bin/caffeinate"), pmset: URL(filePath: "/usr/bin/pmset"),
            killall: URL(filePath: "/usr/bin/killall"), listProcesses: CaffeinateProcess.running))
    }

    static let mainWindowID = "main"

    /// Set when the main window first appears. Only SwiftUI can open its own windows.
    var openMainWindow: (() -> Void)?

    /// Made on first use and then kept, so there is never a second one.
    private lazy var aboutWindow: NSWindow = {
        let content = NSHostingController(rootView: AboutView())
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
