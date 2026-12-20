import SwiftUI

/// Odin type scale. Everything uses the system serif (New York) so text scales with Dynamic Type.
extension Font {
    static let odinDisplay = Font.system(.largeTitle, design: .serif, weight: .semibold)
    static let odinTitle = Font.system(.title2, design: .serif, weight: .semibold)
    static let odinHeadline = Font.system(.headline, design: .serif, weight: .semibold)
    static let odinBody = Font.system(.body, design: .serif)
    static let odinCaption = Font.system(.footnote, design: .serif).italic()
    static let odinLabel = Font.system(.subheadline, design: .serif, weight: .semibold)
    static let odinSmallLabel = Font.system(.caption, design: .serif, weight: .semibold)
    static let odinPageTitle = Font.system(.title, design: .serif, weight: .semibold)
    static let odinChip = Font.system(.footnote, design: .serif, weight: .medium)
}

extension View {
    /// Engraved-style heading: small caps feel through uppercase and wide tracking.
    func odinEngraved(_ font: Font = .odinLabel, tracking: CGFloat = 2.5) -> some View {
        self.font(font)
            .textCase(.uppercase)
            .tracking(tracking)
    }
}

/// UIKit equivalents, for navigation bars and other UIKit-backed chrome.
enum OdinUIFont {
    static func serif(_ style: UIFont.TextStyle, weight: UIFont.Weight = .regular) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        let weighted = base.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        let descriptor = weighted.withDesign(.serif) ?? weighted
        return UIFont(descriptor: descriptor, size: 0)
    }
}
