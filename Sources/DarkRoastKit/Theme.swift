import SwiftUI

/// Colors from the design, for the light and the dark appearance.
struct Theme {
    let background, card, text, muted, border, track, selected, tint, accent, steam: Color
    let button, buttonText, terminal, off: Color

    static let clay = Color(hex: 0xD97757)
    static let ivory = Color(hex: 0xFAF9F5)
    static let danger = Color(hex: 0xA8392B)
    static let idleMug = Color(hex: 0x87867F)
    static let terminalText = Color(hex: 0xB0AEA5)

    static let light = Theme(
        background: ivory, card: .white, text: Color(hex: 0x141413), muted: Color(hex: 0x5E5D59),
        border: Color(hex: 0x1F1E1D, 0.3), track: Color(hex: 0xE8E6DC), selected: .white,
        tint: Color(hex: 0xD97757, 0.14), accent: Color(hex: 0xC6613F), steam: Color(hex: 0x87867F),
        button: Color(hex: 0x141413), buttonText: ivory, terminal: Color(hex: 0x1F1E1D), off: Color(hex: 0xB0AEA5)
    )

    static let dark = Theme(
        background: Color(hex: 0x262624), card: Color(hex: 0x30302E), text: ivory, muted: Color(hex: 0xB0AEA5),
        border: Color(hex: 0xFAF9F5, 0.22), track: Color(hex: 0x1A1918), selected: Color(hex: 0x4D4C48),
        tint: Color(hex: 0xD97757, 0.2), accent: clay, steam: Color(hex: 0xB0AEA5),
        button: ivory, buttonText: Color(hex: 0x141413), terminal: Color(hex: 0x141413), off: Color(hex: 0x5E5D59)
    )

    static func of(_ scheme: ColorScheme) -> Theme { scheme == .dark ? dark : light }
}

extension Color {
    init(hex: UInt32, _ opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
