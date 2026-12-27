import AppKit
import SwiftUI

public struct DarkRoastApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    public init() {}

    public var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView(model: delegate.model)
                .background(WindowStyler())
                .onChange(of: delegate.model.isRunning, initial: true) { _, isRunning in
                    // The bundle's own icon steams. The idle one is swapped in while nothing runs.
                    NSApp.applicationIconImage = isRunning ? nil : NSImage(named: "AppIconIdle")
                }
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = BrewModel()
    private let power = PowerSource()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.isOnBattery = PowerSource.isOnBattery
        power.observe { [model] in
            MainActor.assumeIsolated { model.isOnBattery = PowerSource.isOnBattery }
        }
    }

    // Closing the window leaves caffeinate running. A click on the Dock icon brings the window back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopBeforeQuit()
    }
}

/// Blends the title bar into the content, which SwiftUI can't do on macOS 14.
private struct WindowStyler: NSViewRepresentable {
    final class StylerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor((isDark ? Theme.dark : Theme.light).background)
            }
        }
    }

    func makeNSView(context: Context) -> StylerView { StylerView() }
    func updateNSView(_ view: StylerView, context: Context) {}
}
