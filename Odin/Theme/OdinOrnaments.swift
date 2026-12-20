import SwiftUI

/// The Yggdrasil emblem from the app icon, tintable to any colour.
struct OdinEmblem: View {
    var size: CGFloat = 120
    var color: Color = .odinForest

    var body: some View {
        Image("Emblem")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}

/// A hairline rule with a small diamond at its centre, used to separate sections.
struct OrnamentDivider: View {
    var color: Color = .odinGold

    var body: some View {
        HStack(spacing: 10) {
            rule
            Diamond()
                .stroke(color, lineWidth: 1)
                .frame(width: 9, height: 9)
            rule
        }
        .accessibilityHidden(true)
    }

    private var rule: some View {
        Rectangle()
            .fill(color.opacity(0.6))
            .frame(height: 0.75)
    }
}

/// A section heading in the engraved style, flanked by short gold rules.
struct OdinSectionHeader: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            shortRule
            Text(title)
                .odinEngraved(.odinLabel, tracking: 3)
                .foregroundStyle(Color.odinInkFaded)
            shortRule
        }
        .frame(maxWidth: .infinity)
    }

    private var shortRule: some View {
        Rectangle()
            .fill(Color.odinGold.opacity(0.6))
            .frame(width: 28, height: 0.75)
    }
}

struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            p.closeSubpath()
        }
    }
}

// MARK: - Timeline rail

/// The vertical line and node to the left of a chronicle entry.
struct TimelineRail: View {
    var isTurningPoint = false
    var isHighlighted = false
    var nodeOffset: CGFloat = 18

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Color.odinGold.opacity(0.5))
                .frame(width: 1)
            node.padding(.top, nodeOffset)
        }
        .frame(width: 22)
    }

    @ViewBuilder
    private var node: some View {
        if isTurningPoint {
            Diamond()
                .fill(Color.odinGold)
                .overlay(Diamond().stroke(Color.odinInk.opacity(0.6), lineWidth: 0.75))
                .frame(width: 15, height: 15)
        } else {
            Circle()
                .fill(isHighlighted ? Color.odinForest : Color.odinVellum)
                .overlay(Circle().strokeBorder(Color.odinGold, lineWidth: 1.25))
                .frame(width: 11, height: 11)
        }
    }
}
