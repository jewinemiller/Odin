import SwiftUI

// MARK: - Background

/// Warm parchment with a soft vignette toward the edges.
struct ParchmentBackground: View {
    var body: some View {
        ZStack {
            Color.odinParchment
            RadialGradient(
                colors: [.clear, Color.odinParchmentDeep.opacity(0.45)],
                center: .center,
                startRadius: 220,
                endRadius: 900
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Places the view on the standard Odin parchment background.
    func odinBackground() -> some View {
        background(ParchmentBackground())
    }
}

// MARK: - Card

/// A vellum panel framed by a double gold rule, like a manuscript page border.
struct OdinCardModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.odinVellum, in: .rect(cornerRadius: OdinMetrics.cornerRadius))
            .overlay(goldFrame)
            .shadow(color: Color.odinInk.opacity(0.08), radius: 8, y: 3)
    }

    private var goldFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                .strokeBorder(Color.odinGold.opacity(0.55), lineWidth: 1)
            RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius - 2)
                .strokeBorder(Color.odinGold.opacity(0.3), lineWidth: 0.5)
                .padding(4)
        }
    }
}

extension View {
    func odinCard(padding: CGFloat = 18) -> some View {
        modifier(OdinCardModifier(padding: padding))
    }
}

// MARK: - Map plate

extension View {
    /// Double gold rule around a map, like a printed plate.
    func mapPlateFrame() -> some View {
        self
            .clipShape(.rect(cornerRadius: OdinMetrics.cornerRadius))
            .overlay(
                ZStack {
                    RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                        .strokeBorder(Color.odinGold.opacity(0.8), lineWidth: 1.25)
                    RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius - 2)
                        .strokeBorder(Color.odinGold.opacity(0.4), lineWidth: 0.5)
                        .padding(4)
                }
            )
    }
}

// MARK: - Metrics

enum OdinMetrics {
    static let cornerRadius: CGFloat = 6
    static let screenPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 24
}
