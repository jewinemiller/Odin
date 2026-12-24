import CoreGraphics
import Foundation

/// A point on a river's path, marked with how far through the river's points it is: 2.5 is halfway
/// along the segment after the third point.
struct RiverStop {
    let point: CGPoint
    let mark: Double
}

/// A path that can be measured along: stops evenly spaced on it, and places beside it.
struct RiverPath {
    let stops: [RiverStop]
    let length: Double
    /// How far apart the stops are.
    let spacing: Double

    init(_ line: [RiverStop], spacing usualSpacing: Double = 2) {
        var lengths = [0.0]
        for (a, b) in zip(line, line.dropFirst()) {
            lengths.append(lengths[lengths.count - 1] + hypot(b.point.x - a.point.x, b.point.y - a.point.y))
        }
        length = max(lengths[lengths.count - 1], 0.01)
        let count = max(Int(length / usualSpacing), 1)
        spacing = length / Double(count)
        var even: [RiverStop] = []
        var index = 0
        for step in 0...count {
            let along = Double(step) * spacing
            while index < line.count - 2, lengths[index + 1] < along { index += 1 }
            let part = (along - lengths[index]) / max(lengths[index + 1] - lengths[index], 0.0001)
            even.append(Self.between(line[index], line[index + 1], min(part, 1)))
        }
        stops = even
    }

    var distances: [Double] { stops.indices.map { Double($0) * spacing } }

    /// How far along the path a mark is.
    func distance(toMark mark: Double) -> Double {
        guard mark > 0, let after = stops.firstIndex(where: { $0.mark >= mark }) else { return mark > 0 ? length : 0 }
        guard after > 0 else { return 0 }
        let (a, b) = (stops[after - 1].mark, stops[after].mark)
        return (Double(after - 1) + (mark - a) / max(b - a, 0.0001)) * spacing
    }

    /// The mark part of the way along the path.
    func mark(at along: Double) -> Double {
        let index = index(at: along)
        return Self.between(stops[index], stops[index + 1], min(max(along / spacing - Double(index), 0), 1)).mark
    }

    /// The place `across` to one side of the path, `along` it from the start. Runs straight on past
    /// either end.
    func place(along: Double, across: Double) -> CGPoint {
        let index = index(at: along)
        let base = Self.between(stops[index], stops[index + 1], along / spacing - Double(index)).point
        // The direction over a stretch either side, so small kinks don't throw wide bends about.
        let before = stops[max(index - 4, 0)].point
        let after = stops[min(index + 5, stops.count - 1)].point
        let size = max(hypot(after.x - before.x, after.y - before.y), 0.0001)
        return CGPoint(x: base.x - (after.y - before.y) / size * across, y: base.y + (after.x - before.x) / size * across)
    }

    /// The stop before a place on the path.
    private func index(at along: Double) -> Int { min(max(Int(along / spacing), 0), stops.count - 2) }

    private static func between(_ a: RiverStop, _ b: RiverStop, _ part: Double) -> RiverStop {
        RiverStop(
            point: CGPoint(x: a.point.x + (b.point.x - a.point.x) * part, y: a.point.y + (b.point.y - a.point.y) * part),
            mark: a.mark + (b.mark - a.mark) * part
        )
    }
}
