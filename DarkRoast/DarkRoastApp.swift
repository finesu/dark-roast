import SwiftUI

@main
struct DarkRoastApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var power = PowerSource()

    var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView(brew: appDelegate.brew, power: power)
                .onAppear { appDelegate.openMainWindow = { openWindow(id: "main") } }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Dark Roast") { appDelegate.showAbout() }
            }
        }
    }
}
