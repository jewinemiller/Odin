import CoreGraphics
import Foundation

/// How wide and how rough-banked a river is all along its course. Each segment is as wide as its
/// brush, or the river's; one that widens grows beyond that towards its downstream end. The river
/// passes smoothly from each segment to the next.
struct RiverProfile {
    /// The change from one segment to the next: how far it reaches back into the first and on into
    /// the second.
    private struct Change {
        var before = 0.0
        var after = 0.0
    }

    private let brush: LandBrush
    private let style: RiverStyle
    private let segmentCount: Int
    /// How far along the course each point set for the river is.
    private let points: [Double]
    /// The change at each of those points; none at the first and last.
    private var changes: [Change] = []

    init(course: RiverPath, segmentCount: Int, brush: LandBrush, style: RiverStyle) {
        self.brush = brush
        self.style = style
        self.segmentCount = segmentCount
        points = (0...segmentCount).map { course.distance(toMark: Double($0)) }
        changes = (0...segmentCount).map { $0 == 0 || $0 == segmentCount ? Change() : change(at: $0) }
    }

    /// The river's width and roughness at a distance along it, within one of its segments.
    func brush(at along: Double, in segment: Int) -> LandBrush {
        let own = widened(segment, at: along)
        let (start, end) = (changes[segment], changes[segment + 1])
        if along < points[segment] + start.after {
            let part = (along - points[segment] + start.before) / max(start.before + start.after, 0.001)
            return Self.blend(widened(segment - 1, at: along), own, part)
        }
        if along > points[segment + 1] - end.before {
            let part = (along - points[segment + 1] + end.before) / max(end.before + end.after, 0.001)
            return Self.blend(own, widened(segment + 1, at: along), part)
        }
        return own
    }

    /// A segment's width and roughness before it widens.
    private func base(_ segment: Int) -> LandBrush {
        let own = style.segment(segment)
        return LandBrush(width: own.width ?? brush.width, roughness: own.roughness ?? brush.roughness)
    }

    private func widening(_ segment: Int) -> Double { style.widening(ofSegment: segment, of: segmentCount) }

    private func length(_ segment: Int) -> Double { points[segment + 1] - points[segment] }

    /// What a segment would be at a place if it had no neighbours. It widens steadily all along it,
    /// or with more speed keeps to its base width for longer and then opens out at its end.
    private func widened(_ segment: Int, at along: Double) -> LandBrush {
        var brush = base(segment)
        let widening = widening(segment)
        guard widening > 0 else { return brush }
        let fromStart = style.isReversed ? points[segment + 1] - along : along - points[segment]
        let part = min(max(fromStart / max(length(segment) - closing(segment), 0.001), 0), 1)
        brush.width += widening * pow(part, 1.3 * pow(8, style.wideningSpeed(ofSegment: segment)))
        return brush
    }

    /// How much of the end of a widened segment it takes to close to the width of the next one
    /// downstream, so that widening leaves that one alone. 0 at the mouth.
    private func closing(_ segment: Int) -> Double {
        let next = style.isReversed ? segment - 1 : segment + 1
        guard widening(segment) > 0, (0..<segmentCount).contains(next) else { return 0 }
        let excess = base(segment).width + widening(segment) - base(next).width
        return excess > 0 ? min(2 + excess * 0.6, length(segment) * 0.35) : 0
    }

    private func change(at point: Int) -> Change {
        let (first, second) = (point - 1, point)
        let closing = closing(style.isReversed ? second : first)
        guard closing == 0 else { return style.isReversed ? Change(after: closing) : Change(before: closing) }
        let (a, b) = (widened(first, at: points[point]), widened(second, at: points[point]))
        guard a != b else { return Change() }
        let reach = 10 + abs(a.width - b.width) * 0.7
        return Change(before: min(reach, length(first) / 2), after: min(reach, length(second) / 2))
    }

    private static func blend(_ a: LandBrush, _ b: LandBrush, _ part: Double) -> LandBrush {
        let t = min(max(part, 0), 1)
        let eased = t * t * (3 - 2 * t)
        return LandBrush(width: a.width + (b.width - a.width) * eased, roughness: a.roughness + (b.roughness - a.roughness) * eased)
    }
}
