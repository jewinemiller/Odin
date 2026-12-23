import Foundation

/// How the ripple lines off a map's coasts are drawn. One style covers the whole map.
struct RippleStyle: Equatable, Sendable {
    static let spreads: ClosedRange<Double> = 0.5...3
    static let gaps: ClosedRange<Double> = 0...40

    /// How many lines, from none to all of `CoastRipples.distances`.
    var count = 0
    /// How far apart the lines are, as a multiple of their usual distances.
    var spread = 1.0
    /// The breaks along each line, in the map page's points; 0 for unbroken lines.
    var gap = 0.0
}

extension WorldMap {
    var ripples: RippleStyle {
        get { RippleStyle(count: rippleCount, spread: rippleSpread, gap: rippleGap) }
        set {
            rippleCount = newValue.count
            rippleSpread = newValue.spread
            rippleGap = newValue.gap
        }
    }
}
