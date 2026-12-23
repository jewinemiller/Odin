import CoreGraphics
import Foundation

/// A place along a river: the middle of its water, how wide and rough-banked it is there, and how
/// far through the river's points it is (see `RiverStop`).
struct RiverPlace {
    let point: CGPoint
    var brush: LandBrush
    let mark: Double
    /// Which of the river's segments it's in.
    let segment: Int
}

extension LandStroke {
    /// Where a river really runs, rather than the points set for it. Empty for anything else.
    var course: [RiverPlace] {
        guard let river else { return [] }
        return RiverCourse.places(through: points, brush: brush, style: river)
    }

    /// All of a river's water: its own course, then its tributaries and the channels of its delta.
    var channels: [[RiverPlace]] {
        guard let river, points.count > 1 else { return [course] }
        let course = course
        return [course] + RiverBranches.branches(of: course, through: points, brush: brush, style: river)
    }
}

/// Works out where a river runs from the few points set for it: a smooth path through them, which
/// strays to either side in long sweeps, and which the river then winds along in bends. Its meander
/// sets how much of both.
///
/// Everything random comes from the river's seed and is laid out from its first point, so adding a
/// point at the end leaves the rest as it was. Segments with bends of their own are laid over the
/// rest, so changing one leaves the others alone. Changing the numbers here redraws every saved river.
enum RiverCourse {
    /// Every place along the river, close together and evenly spaced, from the first point set for it
    /// to the last.
    static func places(through points: [CGPoint], brush: LandBrush, style: RiverStyle) -> [RiverPlace] {
        guard points.count > 1 else { return points.map { RiverPlace(point: $0, brush: brush, mark: 0, segment: 0) } }
        let segmentCount = points.count - 1
        let path = wander(path(through: points), style: style)
        let line = meander(along: path, segmentCount: segmentCount, width: brush.width, style: style)
        let course = RiverPath(line, spacing: Coastline.step(for: brush))
        let profile = RiverProfile(course: course, segmentCount: segmentCount, brush: brush, style: style)
        return zip(course.stops, course.distances).map { stop, along in
            let segment = min(Int(stop.mark), segmentCount - 1)
            return RiverPlace(point: stop.point, brush: profile.brush(at: along, in: segment), mark: stop.mark, segment: segment)
        }
    }

    /// The path a river follows, before it strays or bends.
    static func path(through points: [CGPoint]) -> RiverPath { RiverPath(curve(through: points)) }

    /// A smooth curve passing through every point (Catmull–Rom).
    private static func curve(through points: [CGPoint]) -> [RiverStop] {
        guard let first = points.first, let last = points.last, points.count > 2 else {
            return points.enumerated().map { RiverStop(point: $1, mark: Double($0)) }
        }
        let padded = [first] + points + [last]
        var curve = [RiverStop(point: first, mark: 0)]
        for index in 1..<(padded.count - 2) {
            let (a, b, c, d) = (padded[index - 1], padded[index], padded[index + 1], padded[index + 2])
            for step in 1...24 {
                let t = Double(step) / 24
                func blend(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
                }
                curve.append(RiverStop(point: CGPoint(x: blend(a.x, b.x, c.x, d.x), y: blend(a.y, b.y, c.y, d.y)), mark: Double(index - 1) + t))
            }
        }
        return curve
    }

    // MARK: Straying

    /// Pushes the path to either side in long sweeps, but holds it to where it starts and ends.
    private static func wander(_ path: RiverPath, style: RiverStyle) -> RiverPath {
        let sweep = 110.0
        return RiverPath(zip(path.stops, path.distances).map { stop, along in
            let fromEnd = min(along, path.length - along)
            let hold = min(fromEnd / 70, 1)
            let push = MapNoise.noise(along / sweep, 0, seed: style.seed) + 0.5 * MapNoise.noise(along * 2.3 / sweep, 0, seed: style.seed + 1)
            let across = push * 20 * min(meander(at: stop.mark, style: style), 1) * hold * hold * (3 - 2 * hold)
            return RiverStop(point: path.place(along: along, across: across), mark: stop.mark)
        })
    }

    /// The meander at a mark, easing from each segment to the next.
    private static func meander(at mark: Double, style: RiverStyle) -> Double {
        func own(_ segment: Int) -> Double { style.segment(segment).meander ?? style.meander }
        let nearest = Int(mark.rounded())
        guard nearest > 0 else { return own(0) }
        let part = min(max((mark - Double(nearest)) / 0.5 + 0.5, 0), 1)
        return own(nearest - 1) + (own(nearest) - own(nearest - 1)) * part * part * (3 - 2 * part)
    }

    // MARK: Meander

    /// Segments side by side with the same bends of their own.
    private struct Run {
        var segments: ClosedRange<Int>
        let segment: RiverSegment
    }

    /// Bends of a run's own, and how far along the path they reach.
    private struct Stretch {
        let start: Double
        let end: Double
        /// Whether the river's usual bends lie beyond each end.
        let fadesIn: Bool
        let fadesOut: Bool
        let bends: RiverBends

        /// From 0, the river's usual bends, to 1, only its own.
        func strength(at along: Double) -> Double {
            let fade = min(40, (end - start) * 0.35)
            let fromStart = fadesIn ? (along - start) / fade : 1
            let fromEnd = fadesOut ? (end - along) / fade : 1
            let part = min(max(min(fromStart, fromEnd), 0), 1)
            return part * part * (3 - 2 * part)
        }
    }

    /// Winds the river back and forth along its path.
    private static func meander(along path: RiverPath, segmentCount: Int, width: Double, style: RiverStyle) -> [RiverStop] {
        let usual = RiverBends(from: 0, to: path.length, meander: style.meander, width: width, seed: style.seed, isSettled: false)
        let runs = runs(of: style, segmentCount: segmentCount)
        let stretches = runs.map { run in
            let start = path.distance(toMark: Double(run.segments.lowerBound))
            let end = path.distance(toMark: Double(run.segments.upperBound + 1))
            return Stretch(
                start: start,
                end: end,
                fadesIn: run.segments.lowerBound > 0 && !runs.contains { $0.segments.upperBound == run.segments.lowerBound - 1 },
                fadesOut: run.segments.upperBound < segmentCount - 1 && !runs.contains { $0.segments.lowerBound == run.segments.upperBound + 1 },
                bends: RiverBends(from: start, to: end, meander: run.segment.meander ?? style.meander, width: run.segment.width ?? width, seed: run.segment.seed ?? style.seed, isSettled: true)
            )
        }
        let deltaDepth = RiverBranches.deltaDepth(of: style, length: path.length)

        /// How much of its bends the river keeps: it calms down for a delta, whose channels it would
        /// otherwise tangle with.
        func calm(at along: Double, _ mark: Double) -> Double {
            guard deltaDepth > 0 else { return 1 }
            let toMouth = style.isReversed ? along : path.length - along
            let part = min(max((toMouth - deltaDepth) / 40, 0), 1)
            let kept = min(0.6 / max(meander(at: mark, style: style), 0.6), 1)
            return kept + (1 - kept) * part * part * (3 - 2 * part)
        }

        let count = max(Int(path.length * 2), 1)
        return (0...count).map { step in
            let along = path.length * Double(step) / Double(count)
            var shift = usual.shift(at: along)
            if let stretch = stretches.first(where: { $0.start <= along && along <= $0.end }) {
                let own = stretch.bends.shift(at: along)
                let strength = stretch.strength(at: along)
                shift.along += (own.along - shift.along) * strength
                shift.across += (own.across - shift.across) * strength
            }
            let mark = path.mark(at: along)
            let kept = calm(at: along, mark)
            return RiverStop(point: path.place(along: along + shift.along * kept, across: shift.across * kept), mark: mark)
        }
    }

    /// The segments whose bends differ from the river's. Bends suit the width as well as the meander.
    private static func runs(of style: RiverStyle, segmentCount: Int) -> [Run] {
        var runs: [Run] = []
        for index in 0..<segmentCount {
            let segment = style.segment(index)
            guard segment.meander != nil || segment.width != nil else { continue }
            if let last = runs.last, last.segments.upperBound == index - 1,
               last.segment.meander == segment.meander, last.segment.width == segment.width, last.segment.seed == segment.seed {
                runs[runs.count - 1].segments = last.segments.lowerBound...index
            } else {
                runs.append(Run(segments: index...index, segment: segment))
            }
        }
        return runs
    }
}
