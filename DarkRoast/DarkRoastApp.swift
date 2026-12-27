import SwiftUI

@main
struct DarkRoastApp: App {
    @State private var power = PowerSource()

    var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView(power: power)
        }
        .windowResizability(.contentSize)
    }
}
