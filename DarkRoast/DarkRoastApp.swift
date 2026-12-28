import SwiftUI

@main
struct DarkRoastApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var power = PowerSource()

    var body: some Scene {
        Window(Text(verbatim: "Dark Roast"), id: AppDelegate.mainWindowID) {
            ContentView(brew: appDelegate.brew, power: power)
                .onAppear { appDelegate.openMainWindow = { openWindow(id: AppDelegate.mainWindowID) } }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Dark Roast") { appDelegate.showAbout() }
                Button("Check for Updates…") { appDelegate.updates.check() }
                    .disabled(!appDelegate.updates.canCheck)
            }
        }
    }
}
