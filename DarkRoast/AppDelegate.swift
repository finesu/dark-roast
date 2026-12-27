import AppKit
import SwiftUI

/// The parts of the app's behavior that SwiftUI has no setting for on macOS 14.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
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
}
