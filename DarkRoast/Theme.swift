import SwiftUI

/// Colors from the design, for the light and the dark appearance.
struct Theme {
    let background, text, muted, line, track, selected, card, tint, accent: Color
    let button, buttonText, terminal, off, link, steam: Color
    /// Laid over a pressed button. The filled Start and Stop have their own.
    let pressed, buttonPressed: Color

    // The same in both appearances.
    static let clay = Color(hex: 0xD97757)
    static let ivory = Color(hex: 0xFAF9F5)
    static let idleMug = Color(hex: 0x87867F)
    static let checkbox = Color(hex: 0xB5532F)
    static let danger = Color(hex: 0xA8392B)
    static let terminalHeader = Color(hex: 0xB0AEA5)
    static let terminalCommand = Color(hex: 0x9C9A92)

    static let light = Theme(
        background: ivory, text: Color(hex: 0x141413), muted: Color(hex: 0x5E5D59),
        line: Color(hex: 0x1F1E1D, opacity: 0.3), track: Color(hex: 0xE8E6DC), selected: .white, card: .white,
        tint: Color(hex: 0xD97757, opacity: 0.14), accent: Color(hex: 0xC6613F),
        button: Color(hex: 0x141413), buttonText: ivory, terminal: Color(hex: 0x1F1E1D), off: Color(hex: 0xB0AEA5),
        link: Color(hex: 0xA84A2A), steam: Color(hex: 0x87867F),
        // The button is almost black, so only a lighter one can be seen.
        pressed: .black.opacity(0.1), buttonPressed: .white.opacity(0.2))

    static let dark = Theme(
        background: Color(hex: 0x262624), text: ivory, muted: Color(hex: 0xB0AEA5),
        line: Color(hex: 0xFAF9F5, opacity: 0.22), track: Color(hex: 0x1A1918), selected: Color(hex: 0x4D4C48), card: Color(hex: 0x30302E),
        tint: Color(hex: 0xD97757, opacity: 0.2), accent: clay,
        button: ivory, buttonText: Color(hex: 0x141413), terminal: Color(hex: 0x141413), off: Color(hex: 0x5E5D59),
        link: Color(hex: 0xE8957A), steam: Color(hex: 0xB0AEA5),
        pressed: .black.opacity(0.2), buttonPressed: .black.opacity(0.15))

    static func of(_ scheme: ColorScheme) -> Theme { scheme == .dark ? dark : light }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity)
    }
}
