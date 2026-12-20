import SwiftUI

/// Width buckets that every screen designs for.
/// - compact: a standard iPhone, or the iPhone Duo folded.
/// - regular: the iPhone Duo unfolded in portrait.
/// - wide: the iPhone Duo unfolded in landscape.
enum LayoutClass {
    case compact, regular, wide

    init(width: CGFloat) {
        switch width {
        case 900...: self = .wide
        case 600...: self = .regular
        default: self = .compact
        }
    }
}

/// Measures the space available and hands the matching `LayoutClass` to its content.
struct AdaptiveLayout<Content: View>: View {
    @ViewBuilder var content: (LayoutClass) -> Content

    var body: some View {
        GeometryReader { geo in
            content(LayoutClass(width: geo.size.width))
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// Lays children out left to right, wrapping onto new rows. Used for chips and tags.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let origins = arrange(width: bounds.width, subviews: subviews).origins
        for (subview, origin) in zip(subviews, origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (origins, CGSize(width: widest, height: y + rowHeight))
    }
}
