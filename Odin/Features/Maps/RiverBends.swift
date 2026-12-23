import CoreGraphics
import Foundation

/// A run of bends laid along part of a river's path, one after another on alternate sides. A bend
/// leaves the path at an angle and swings round to come back at the same angle, which is the shape
/// real meanders take. Up to a meander of 1 the angle stays under a right angle; past that the river
/// swings back on itself.
struct RiverBends {
    /// How far a place on the path is moved along it and to its side.
    struct Shift {
        var along = 0.0
        var across = 0.0
    }

    private struct Bend {
        let start: Double
        let length: Double
        let side: Double
        /// From (0, 0) to (1, 0).
        let shape: [CGPoint]
    }

    private static let steps = 48
    private var bends: [Bend] = []

    /// Bends from one distance along the path to another. A run within a river is `settled`: it
    /// starts and ends in line with the path, so it joins what's either side.
    init(from first: Double, to end: Double, meander: Double, width: Double, seed: Int, isSettled: Bool) {
        guard meander > 0.02 else { return }
        let usualLength = (width * 0.6 + 5) * (5.5 - meander)

        // Past a meander of 1 every bend is a strong one.
        let least = 0.55 + 0.3 * max(meander - 1, 0)

        /// From 0 to 1, fixed for each bend and purpose.
        func random(_ bend: Int, _ purpose: Int) -> Double { (MapNoise.value(bend, purpose, seed) + 1) / 2 }
        func angle(_ bend: Int) -> Double {
            let angle = meander * (least + (1 - least) * random(bend, 1))
            return bend == 0 ? angle * (isSettled ? 0 : 0.5) : angle
        }

        var start = first
        while start < end {
            let index = bends.count
            var length = usualLength * (0.75 + 0.5 * random(index, 2))
            let isLast = end - start < length * 1.6
            if isLast { length = end - start }
            bends.append(Bend(
                start: start,
                length: length,
                side: index.isMultiple(of: 2) ? 1 : -1,
                shape: Self.shape(from: angle(index), to: isLast && isSettled ? 0 : angle(index + 1))
            ))
            start += length
        }
    }

    func shift(at along: Double) -> Shift {
        guard let bend = bends.last(where: { $0.start <= along }) else { return Shift() }
        let step = min(max((along - bend.start) / bend.length, 0), 1) * Double(Self.steps)
        let index = min(Int(step), Self.steps - 1)
        let (a, b, part) = (bend.shape[index], bend.shape[index + 1], step - Double(index))
        return Shift(
            along: (a.x + (b.x - a.x) * part - step / Double(Self.steps)) * bend.length,
            across: (a.y + (b.y - a.y) * part) * bend.length * bend.side
        )
    }

    /// One bend, from (0, 0) to (1, 0), leaving at one angle and coming back at another.
    private static func shape(from first: Double, to last: Double) -> [CGPoint] {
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
