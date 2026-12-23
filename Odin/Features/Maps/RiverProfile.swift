import CoreGraphics
import Foundation

/// How wide and how rough-banked a river is all along its course: growing from its source to its
/// mouth, except in segments with a width of their own, and passing smoothly from one segment to the
/// next.
struct RiverProfile {
    /// The change from one segment to the next: how far it reaches back into the first and on into
    /// the second.
    private struct Change {
        var before = 0.0
        var after = 0.0
    }

    private let brush: LandBrush
    private let style: RiverStyle
    private let length: Double
    /// How far along the course each point set for the river is.
    private let points: [Double]
    /// The change at each of those points; none at the first and last.
    private var changes: [Change] = []

    init(course: RiverPath, segmentCount: Int, brush: LandBrush, style: RiverStyle) {
        self.brush = brush
        self.style = style
        length = course.length
        points = (0...segmentCount).map { course.distance(toMark: Double($0)) }
        changes = (0...segmentCount).map { $0 == 0 || $0 == segmentCount ? Change() : change(at: $0) }
    }

    /// The river's width and roughness at a distance along it, within one of its segments.
    func brush(at along: Double, in segment: Int) -> LandBrush {
        let own = target(of: segment, at: along)
        let (start, end) = (changes[segment], changes[segment + 1])
        if along < points[segment] + start.after {
            let part = (along - points[segment] + start.before) / max(start.before + start.after, 0.001)
            return Self.blend(target(of: segment - 1, at: along), own, part)
        }
        if along > points[segment + 1] - end.before {
            let part = (along - points[segment + 1] + end.before) / max(end.before + end.after, 0.001)
            return Self.blend(own, target(of: segment + 1, at: along), part)
        }
        return own
    }

    /// What a segment would be at a place if it had no neighbours.
    private func target(of segment: Int, at along: Double) -> LandBrush {
        let own = style.segment(segment)
        return LandBrush(width: own.width ?? usualWidth(at: along), roughness: own.roughness ?? brush.roughness)
    }

    /// The width of the river where no segment sets its own: growing from its source to its mouth,
    /// or, with some speed, to a place before it.
    private func usualWidth(at along: Double) -> Double {
        let full = brush.width
        let source = max(full * (1 - 0.92 * style.widening), min(full, 0.8))
        let fromSource = (style.isReversed ? length - along : along) / length
        let part = min(max(fromSource, 0) / pow(0.06, style.wideningSpeed), 1)
        // At its slowest it grows quickest near the source, as rivers do. Faster, it eases to its
        // full width, or the banks would have a corner there.
        let easing = min(style.wideningSpeed * 4, 1)
        let grown = pow(part, 0.8) * (1 - easing) + part * part * (3 - 2 * part) * easing
        return source + (full - source) * grown
    }

    /// At its slowest a change takes from the middle of one segment to the middle of the next; at
    /// its quickest, little further than it is wide.
    private func change(at point: Int) -> Change {
        let place = points[point]
        let (first, second) = (target(of: point - 1, at: place), target(of: point, at: place))
        guard first != second else { return Change() }
        let quickest = 2 + abs(first.width - second.width) * 0.4
        let speed = changeSpeed(at: point)
        func reach(_ half: Double) -> Double { half * pow(min(quickest / max(half, 0.001), 1), speed) }
        return Change(before: reach((place - points[point - 1]) / 2), after: reach((points[point + 1] - place) / 2))
    }

    /// A segment's own speed goes for both its ends; two that meet share the difference.
    private func changeSpeed(at point: Int) -> Double {
        let own = [point - 1, point].compactMap { style.segment($0).wideningSpeed }
        return own.isEmpty ? style.wideningSpeed : own.reduce(0, +) / Double(own.count)
    }

    private static func blend(_ a: LandBrush, _ b: LandBrush, _ part: Double) -> LandBrush {
        let t = min(max(part, 0), 1)
        let eased = t * t * (3 - 2 * t)
        return LandBrush(width: a.width + (b.width - a.width) * eased, roughness: a.roughness + (b.roughness - a.roughness) * eased)
    }
}
