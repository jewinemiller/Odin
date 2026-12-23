import CoreGraphics
import Foundation

/// Works out where a river runs from the few points set for it: a smooth path through them, which
/// strays to either side in long sweeps, and which the river then winds along in bends. Its meander
/// sets how much of both.
///
/// Everything random comes from the river's seed and is laid out from its source, so adding a point
/// at the end leaves the rest as it was. Changing the numbers here redraws every saved river.
enum RiverCourse {
    /// Every place along the river, close together and evenly spaced, from the first point set for it
    /// to the last.
    static func places(through points: [CGPoint], brush: LandBrush, style: RiverStyle) -> [RiverPlace] {
        let line = line(through: points, width: brush.width, style: style)
        guard line.count > 1 else { return line.map { RiverPlace(point: $0, width: brush.width) } }
        let path = RiverPath(line, spacing: Coastline.step(for: brush))
        return zip(path.points, path.distances).map { point, along in
            let part = along / path.length
            return RiverPlace(point: point, width: width(downstream: style.isReversed ? 1 - part : part, brush: brush, style: style))
        }
    }

    /// How wide the river is part of the way (0 to 1) from its source to its mouth, where it's at its
    /// full width. It grows quickest near the source, as rivers do.
    private static func width(downstream part: Double, brush: LandBrush, style: RiverStyle) -> Double {
        let full = brush.width
        let source = max(full * (1 - 0.92 * style.widening), min(full, 0.8))
        return source + (full - source) * pow(part, 0.8)
    }

    /// The middle of the river's water.
    private static func line(through points: [CGPoint], width: Double, style: RiverStyle) -> [CGPoint] {
        guard points.count > 1 else { return points }
        let path = RiverPath(curve(through: points))
        guard style.meander > 0.02 else { return path.points }
        return meander(along: wander(path, style: style), width: width, style: style)
    }

    /// A smooth curve passing through every point (Catmull–Rom).
    private static func curve(through points: [CGPoint]) -> [CGPoint] {
        guard let first = points.first, let last = points.last, points.count > 2 else { return points }
        let padded = [first] + points + [last]
        var curve = [first]
        for index in 1..<(padded.count - 2) {
            let (a, b, c, d) = (padded[index - 1], padded[index], padded[index + 1], padded[index + 2])
            for step in 1...24 {
                let t = Double(step) / 24
                func blend(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
                }
                curve.append(CGPoint(x: blend(a.x, b.x, c.x, d.x), y: blend(a.y, b.y, c.y, d.y)))
            }
        }
        return curve
    }

    // MARK: Straying

    /// Pushes the path to either side in long sweeps, but holds it to where it starts and ends.
    private static func wander(_ path: RiverPath, style: RiverStyle) -> RiverPath {
        let sweep = 110.0
        let reach = 20 * style.meander
        return RiverPath(path.distances.map { along in
            let fromEnd = min(along, path.length - along)
            let hold = min(fromEnd / 70, 1)
            let push = MapNoise.noise(along / sweep, 0, seed: style.seed) + 0.5 * MapNoise.noise(along * 2.3 / sweep, 0, seed: style.seed + 1)
            return path.place(along: along, across: push * reach * hold * hold * (3 - 2 * hold))
        })
    }

    // MARK: Meander

    /// Winds back and forth along a path, one bend after another on alternate sides. A bend leaves
    /// the path at an angle and swings round to come back at the same angle, which is the shape real
    /// meanders take. The angle stays under a right angle, so the river never doubles back.
    private static func meander(along path: RiverPath, width: Double, style: RiverStyle) -> [CGPoint] {
        let usualLength = (width * 0.6 + 5) * (5.5 - style.meander)
        var river: [CGPoint] = []
        var start = 0.0
        var bend = 0

        /// From 0 to 1, fixed for each bend and purpose.
        func random(_ bend: Int, _ purpose: Int) -> Double { (MapNoise.value(bend, purpose, style.seed) + 1) / 2 }
        func angle(_ bend: Int) -> Double {
            let angle = style.meander * (0.55 + 0.45 * random(bend, 1))
            return bend == 0 ? angle * 0.5 : angle
        }

        while start < path.length {
            var length = usualLength * (0.75 + 0.5 * random(bend, 2))
            if path.length - start < length * 1.6 { length = path.length - start }
            let side: Double = bend.isMultiple(of: 2) ? 1 : -1

            river += bendShape(from: angle(bend), to: angle(bend + 1)).map {
                path.place(along: start + $0.x * length, across: $0.y * length * side)
            }
            start += length
            bend += 1
        }
        return river
    }

    /// One bend, from (0, 0) to (1, 0), leaving at one angle and coming back at another.
    private static func bendShape(from first: Double, to last: Double) -> [CGPoint] {
        let steps = 48
        var shape = [CGPoint.zero]
        var point = CGPoint.zero
        for step in 0..<steps {
            let t = (Double(step) + 0.5) / Double(steps)
            let heading = cos(.pi * t) * (first + (last - first) * t)
            point.x += cos(heading)
            point.y += sin(heading)
            shape.append(point)
        }
        // Differing angles leave the end a little off the path; spread that along the bend.
        let end = point
        return shape.enumerated().map { index, point in
            CGPoint(x: point.x / end.x, y: (point.y - end.y * Double(index) / Double(steps)) / end.x)
        }
    }
}

extension LandStroke {
    /// Where a river really runs, rather than the points set for it. Empty for anything else.
    var course: [RiverPlace] {
        guard let river else { return [] }
        return RiverCourse.places(through: points, brush: brush, style: river)
    }
}

/// A place along a river: the middle of its water, and how wide it is there.
struct RiverPlace {
    let point: CGPoint
    let width: Double
}

/// A path that can be measured along: points evenly spaced on it, and places beside it.
private struct RiverPath {
    let points: [CGPoint]
    let length: Double
    private let spacing: Double

    init(_ line: [CGPoint], spacing usualSpacing: Double = 2) {
        var lengths = [0.0]
        for (a, b) in zip(line, line.dropFirst()) { lengths.append(lengths[lengths.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
        length = max(lengths[lengths.count - 1], 0.01)
        let count = max(Int(length / usualSpacing), 1)
        spacing = length / Double(count)
        var even: [CGPoint] = []
        var index = 0
        for step in 0...count {
            let along = Double(step) * spacing
            while index < line.count - 2, lengths[index + 1] < along { index += 1 }
            let part = (along - lengths[index]) / max(lengths[index + 1] - lengths[index], 0.0001)
            even.append(Self.between(line[index], line[index + 1], min(part, 1)))
        }
        points = even
    }

    var distances: [Double] { points.indices.map { Double($0) * spacing } }

    /// The place `across` to one side of the path, `along` it from the start. Runs straight on past
    /// either end.
    func place(along: Double, across: Double) -> CGPoint {
        let index = min(max(Int(along / spacing), 0), points.count - 2)
        let base = Self.between(points[index], points[index + 1], along / spacing - Double(index))
        // The direction over a stretch either side, so small kinks don't throw wide bends about.
        let before = points[max(index - 4, 0)]
        let after = points[min(index + 5, points.count - 1)]
        let size = max(hypot(after.x - before.x, after.y - before.y), 0.0001)
        return CGPoint(x: base.x - (after.y - before.y) / size * across, y: base.y + (after.x - before.x) / size * across)
    }

    private static func between(_ a: CGPoint, _ b: CGPoint, _ part: Double) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part)
    }
}
