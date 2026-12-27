import SwiftUI

@main
struct DarkRoastApp: App {
    @State private var power = PowerSource()

    var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView(power: power)
                .background(TitleBarBlender())
        }
        .windowResizability(.contentSize)
    }
}

/// Gives the title bar the color of the content. SwiftUI has no reliable way to do it on macOS 14,
/// so this reaches the AppKit window behind the view.
private struct TitleBarBlender: NSViewRepresentable {
    final class BlenderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.titlebarAppearsTransparent = true
            // AppKit asks for the color again when the appearance changes.
            window?.backgroundColor = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor((isDark ? Theme.dark : Theme.light).background)
            }
        }
    }

    func makeNSView(context: Context) -> BlenderView { BlenderView() }
    func updateNSView(_ view: BlenderView, context: Context) {}
}
