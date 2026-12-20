import SwiftUI

/// Solid forest button with a fine gold inset rule. Use for the main action on a screen.
struct OdinPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .odinEngraved(.odinLabel, tracking: 2)
            .foregroundStyle(Color.odinParchment)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(
                configuration.isPressed ? Color.odinForestDeep : Color.odinForest,
                in: .rect(cornerRadius: OdinMetrics.cornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius - 2)
                    .strokeBorder(Color.odinGoldLeaf.opacity(0.6), lineWidth: 0.75)
                    .padding(3)
            )
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

/// Outlined ink button. Use for secondary actions.
struct OdinSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .odinEngraved(.odinLabel, tracking: 2)
            .foregroundStyle(Color.odinForest)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(
                configuration.isPressed ? Color.odinParchmentDeep : Color.odinVellum,
                in: .rect(cornerRadius: OdinMetrics.cornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                    .strokeBorder(Color.odinForest.opacity(0.7), lineWidth: 1)
            )
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

/// Shared press feedback for all Odin buttons.
private struct PressEffect: ViewModifier {
    let isPressed: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}

extension ButtonStyle where Self == OdinPrimaryButtonStyle {
    static var odinPrimary: OdinPrimaryButtonStyle { .init() }
}

extension ButtonStyle where Self == OdinSecondaryButtonStyle {
    static var odinSecondary: OdinSecondaryButtonStyle { .init() }
}
