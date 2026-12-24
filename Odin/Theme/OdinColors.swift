import SwiftUI

/// The Odin palette: parchment, ink, forest and gold leaf, like an illuminated map.
extension Color {
    // Surfaces
    static let odinParchment = Color(hex: 0xF8F3E7)      // app background: fresh, lightly tanned parchment
    static let odinParchmentDeep = Color(hex: 0xEDE4D0)  // background vignette, pressed states, input wells
    static let odinVellum = Color(hex: 0xFDFBF6)         // cards and raised surfaces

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
    static let odinTide = Color(hex: 0x5E7F80)           // water on maps
    static let odinOcean = Color(hex: 0xB9C8D4)          // the sea a map starts as
    static let odinRipple = Color(hex: 0x4F6E80)         // ripple lines off its coasts
    static let odinLand = Color(hex: 0xEFE3C4)           // land drawn on it
    static let odinSand = Color(hex: 0xF9F1D8)           // sandbars and beaches: paler than land
    static let odinSandEdge = Color(hex: 0xB59F6E)       // the line round them
    static let odinFoam = Color(hex: 0xFFFFFF)           // rapids and falling water
    static let odinReed = Color(hex: 0x5F7049)           // marsh reeds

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
