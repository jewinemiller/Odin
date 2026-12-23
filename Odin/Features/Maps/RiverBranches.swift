import CoreGraphics
import Foundation

/// Grows a river's branches: the tributaries that join it along the way, and the channels of the
/// delta at its mouth. Each is a small river of its own.
///
/// Everything random comes from the river's seed, by how far along the river's path a branch is, so
/// branches hold still while the river is adjusted. Changing the numbers here redraws every saved river.
enum RiverBranches {
    static func branches(of course: [RiverPlace], through points: [CGPoint], brush: LandBrush, style: RiverStyle) -> [[RiverPlace]] {
        guard course.count > 1, style.hasBranches else { return [] }
        let river = River(course: course, path: RiverCourse.path(through: points), brush: brush, style: style)
        return tributaries(of: river) + delta(of: river)
    }

    private struct River {
        let course: [RiverPlace]
        /// The path it follows, before it strays or bends.
        let path: RiverPath
        let brush: LandBrush
        let style: RiverStyle

        /// Where it runs, from a distance along its path.
        func place(at along: Double) -> RiverPlace {
            let mark = path.mark(at: along)
            return course.first { $0.mark >= mark } ?? course[course.count - 1]
        }

        /// The way it flows, on the whole, at a distance along its path.
        func flow(at along: Double) -> CGVector {
            let before = path.place(along: max(along - 25, 0), across: 0)
            let after = path.place(along: min(along + 25, path.length), across: 0)
            let size = max(hypot(after.x - before.x, after.y - before.y), 0.0001) * (style.isReversed ? -1 : 1)
            return CGVector(dx: (after.x - before.x) / size, dy: (after.y - before.y) / size)
        }

        /// From 0 to 1, fixed for each branch and purpose.
        func random(_ branch: Int, _ purpose: Int) -> Double { (MapNoise.value(branch, 100 + purpose, style.seed) + 1) / 2 }
    }

    /// A direction turned by an angle, towards one side (1) or the other (-1).
    private static func turned(_ direction: CGVector, by angle: Double, side: Double) -> CGVector {
        let (across, along) = (sin(angle) * side, cos(angle))
        return CGVector(dx: direction.dx * along - direction.dy * across, dy: direction.dy * along + direction.dx * across)
    }

    private static func point(_ start: CGPoint, _ direction: CGVector, _ distance: Double) -> CGPoint {
        CGPoint(x: start.x + direction.dx * distance, y: start.y + direction.dy * distance)
    }

    // MARK: Tributaries

    /// How far apart along the river's path tributaries can join.
    private static let spacing = 28.0
    /// How near a tributary may come to other water, beyond where it joins.
    private static let clearance = 7.0

    /// There's a fixed place for a tributary every so often along the river, and each has a point on
    /// the slider at which it appears. They're laid in that order, so each keeps clear of those
    /// already there and none moves as more are added.
    private static func tributaries(of river: River) -> [[RiverPlace]] {
        let places = (0..<Int(river.path.length / spacing)).map { (index: $0, along: (Double($0) + 0.2 + 0.6 * river.random($0, 0)) * spacing) }
        var laid: [[RiverPlace]] = []
        for place in places.sorted(by: { river.random($0.index, 1) < river.random($1.index, 1) }) {
            let join = river.place(at: place.along)
            let own = river.style.segment(join.segment)
            let toMouth = river.style.isReversed ? place.along : river.path.length - place.along
            guard river.random(place.index, 1) < own.tributaries ?? river.style.tributaries, toMouth > max(30, deltaDepth(of: river.style, length: river.path.length)) else { continue }
            let reach = 25 + 150 * (own.tributaryLength ?? river.style.tributaryLength)
            let tributary = tributary(place.index, joining: join, at: place.along, reach: reach, of: river)
            guard let clear = clear(tributary, joining: join, course: river.course, others: laid) else { continue }
            laid.append(tapered(clear))
        }
        return laid
    }

    /// Runs from its source to the middle of the river, which it meets slanting downstream.
    private static func tributary(_ index: Int, joining join: RiverPlace, at along: Double, reach: Double, of river: River) -> [RiverPlace] {
        let flow = river.flow(at: along)
        let length = reach * (0.55 + 0.45 * river.random(index, 2))
        // From the outside of a bend, where there's room, or else either side.
        let middle = river.path.place(along: along, across: 0)
        let outward = flow.dx * (join.point.y - middle.y) - flow.dy * (join.point.x - middle.x)
        let isBend = abs(outward) > 4
        // Turning from upstream swaps the sides.
        let side: Double = (isBend ? outward > 0 : river.random(index, 3) > 0.5) ? -1 : 1
        let upstream = CGVector(dx: -flow.dx, dy: -flow.dy)
        let angle = 0.7 + 0.5 * river.random(index, 4)
        let halfway = point(join.point, turned(upstream, by: angle, side: side), length * 0.5)
        let source = point(halfway, turned(upstream, by: angle - 0.5 + river.random(index, 5), side: side), length * 0.5)

        let width = min(join.brush.width * (0.4 + 0.25 * river.random(index, 6)), 1.5 + length * 0.09)
        let meander = river.style.segment(join.segment).meander ?? river.style.meander
        return RiverCourse.places(
            through: [source, halfway, join.point],
            brush: LandBrush(width: max(width, 1), roughness: join.brush.roughness),
            style: RiverStyle(meander: min(0.2 + meander * 0.7, 1.1), seed: river.style.seed + 1000 + index)
        )
    }

    /// The part of a tributary, back from where it joins, that keeps clear of other water; nil if
    /// that's hardly any.
    private static func clear(_ tributary: [RiverPlace], joining join: RiverPlace, course: [RiverPlace], others: [[RiverPlace]]) -> [RiverPlace]? {
        // Every few places is near enough, and far quicker.
        let step = 4
        let river = stride(from: 0, to: course.count, by: step).map { course[$0] }
        let water = others.flatMap { other in stride(from: 0, to: other.count, by: step).map { other[$0] } }
        func touches(_ places: [RiverPlace], _ point: CGPoint) -> Bool {
            places.contains { hypot($0.point.x - point.x, $0.point.y - point.y) < $0.brush.width / 2 + clearance }
        }

        var start = tributary.count - 1
        var hasLeft = false
        while start > step {
            let point = tributary[start - step].point
            let isByRiver = touches(river, point)
            if !isByRiver { hasLeft = true }
            // Still beside the river well after leaving it, it would only double it.
            let fromJoin = hypot(point.x - join.point.x, point.y - join.point.y)
            guard !touches(water, point), hasLeft ? !isByRiver : fromJoin < join.brush.width / 2 + 13 else { break }
            start -= step
        }
        if start <= step { start = 0 }
        let kept = Array(tributary[start...])
        guard let source = kept.first, hypot(source.point.x - join.point.x, source.point.y - join.point.y) > join.brush.width / 2 + 16 else { return nil }
        return kept
    }

    /// Grows a tributary from a thin source to its full width where it joins.
    private static func tapered(_ tributary: [RiverPlace]) -> [RiverPlace] {
        tributary.enumerated().map { index, place in
            var place = place
            let part = Double(index) / Double(max(tributary.count - 1, 1))
            place.brush.width = max(place.brush.width * (0.12 + 0.88 * pow(part, 0.8)), 0.8)
            return place
        }
    }

    // MARK: Delta

    /// How far before its mouth a river starts to split up; 0 with no delta.
    static func deltaDepth(of style: RiverStyle, length: Double) -> Double {
        style.delta > 0 ? min(35 + 130 * style.delta, length * 0.7) : 0
    }

    /// Channels leave the river on both sides one after another on its way to the mouth, and fan out
    /// to a front that runs across it there. The first to leave reach furthest to the side, so none cross.
    private static func delta(of river: River) -> [[RiverPlace]] {
        let size = river.style.delta
        guard size > 0 else { return [] }
        let depth = deltaDepth(of: river.style, length: river.path.length)
        let count = 2 + Int((size * 6).rounded())
        let mouth = river.path.place(along: river.style.isReversed ? 0 : river.path.length, across: 0)
        let last = river.style.segment(river.style.lastSegment(of: Int(river.path.stops[river.path.stops.count - 1].mark.rounded())))
        let width = last.width ?? river.brush.width
        let facing = river.flow(at: river.style.isReversed ? depth / 2 : river.path.length - depth / 2)
        let firstSide: Double = river.random(0, 20) > 0.5 ? 1 : -1

        return (0..<count).map { index in
            let side = index.isMultiple(of: 2) ? firstSide : -firstSide
            // From 0 for the outermost to nearly 1 for those that leave last.
            let order = (Double(index) + 0.5 * river.random(index, 21)) / Double(count)
            let toMouth = depth * (1 - 0.75 * order)
            let leave = river.place(at: river.style.isReversed ? toMouth : river.path.length - toMouth)
            let aside = depth * (0.95 - 0.75 * order) * (0.9 + 0.2 * river.random(index, 22))
            // Runs on past the front, as coasts are seldom straight.
            let end = point(point(mouth, turned(facing, by: .pi / 2, side: side), aside), facing, depth * 0.12)
            let distance = hypot(end.x - leave.point.x, end.y - leave.point.y)
            let halfway = point(point(leave.point, CGVector(dx: (end.x - leave.point.x) / distance, dy: (end.y - leave.point.y) / distance), distance * 0.5), turned(facing, by: .pi / 2, side: side), distance * 0.08)
            return RiverCourse.places(
                through: [leave.point, halfway, end],
                brush: LandBrush(width: max(width * (0.45 + 0.3 * river.random(index, 23)), 1.2), roughness: last.roughness ?? river.brush.roughness),
                style: RiverStyle(meander: min(0.35 + river.style.meander * 0.4, 0.9), seed: river.style.seed + 2000 + index)
            )
        }
    }
}
