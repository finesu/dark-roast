import SwiftUI

struct ContentView: View {
    private let settings = CaffeinateSettings()

    var body: some View {
        VStack(spacing: 8) {
            Text("Dark Roast")
                .font(.title)
            Text(settings.shellLine)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
        }
        .padding(24)
        .frame(width: 340)
    }
}
