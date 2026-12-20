import SwiftUI

/// The Odin palette: parchment, ink, forest and gold leaf, like an illuminated map.
extension Color {
    // Surfaces
    static let odinParchment = Color(hex: 0xF4ECD8)      // app background
    static let odinParchmentDeep = Color(hex: 0xE8DCBF)  // background vignette, pressed states
    static let odinVellum = Color(hex: 0xFBF7EC)         // cards and raised surfaces

    // Text
    static let odinInk = Color(hex: 0x2B2118)            // primary text
    static let odinInkFaded = Color(hex: 0x6B5B4A)       // secondary text
    static let odinInkGhost = Color(hex: 0xA39581)       // placeholders, disabled

    // Accents
    static let odinForest = Color(hex: 0x2F4A3A)         // primary action, tint
    static let odinForestDeep = Color(hex: 0x1C3027)     // primary action pressed
    static let odinGold = Color(hex: 0xB08D3C)           // ornament, borders, highlights
    static let odinGoldLeaf = Color(hex: 0xE0C27A)       // ornament on dark surfaces
    static let odinEmber = Color(hex: 0x7A2E2E)          // destructive actions, warnings

    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
