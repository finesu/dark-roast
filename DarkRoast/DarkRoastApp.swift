import SwiftUI

@main
struct DarkRoastApp: App {
    var body: some Scene {
        Window("Dark Roast", id: "main") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
