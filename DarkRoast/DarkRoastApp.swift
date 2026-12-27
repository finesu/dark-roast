import SwiftUI

@main
struct DarkRoastApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var power = PowerSource()

    var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView(power: power)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Dark Roast") { appDelegate.showAbout() }
            }
        }
    }
}
