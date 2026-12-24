import CoreGraphics
import Foundation

/// Outlines a river from its course: a bank down either side, as far apart as the river is wide at
/// each place, and roughened by the same noise as the coasts.
enum RiverBanks {
    /// Steps along the river in each piece of the outline.
    private static let pieceLength = 64

    /// A place along the river and its two banks, before they're roughened.
    private struct Section {
        let place: RiverPlace
        let left: CGPoint
        let right: CGPoint
    }

    /// A river's water. Its channels overlap, so fill it with the winding rule.
    struct Water {
        let outline: CGPath
        /// How far islands and sand can go: the water and a little of its banks. Nil if it wasn't asked for.
        let reach: CGPath?
    }

    static func water(of river: RiverNetwork, withReach: Bool) -> Water {
        let whole = CGMutablePath()
        var reach: CGPath = CGMutablePath()
        for (channel, course) in zip(river.channels, river.courses) {
            let water = withoutSpecks(outline(along: course, brush: channel.brush).normalized())
            whole.addPath(water)
            guard withReach else { continue }
            let margin = min(max(channel.brush.width * 0.15, 1), 4)
            let edge = water.copy(strokingWithWidth: margin * 2, lineCap: .round, lineJoin: .round, miterLimit: 1)
            reach = reach.union(water).union(edge)
        }
        return Water(outline: whole, reach: withReach ? reach : nil)
    }

    /// Some ground with a river cut through it, and what's drawn on the river. Give the river's water
    /// if it's been worked out.
    static func cut(_ river: RiverNetwork, through ground: MapGround, water: Water? = nil) -> MapGround {
        let water = water ?? self.water(of: river, withReach: !river.paint.isEmpty)
        var cut = ground
        cut.land = ground.land.subtracting(water.outline)
        cut.coverScenery(with: water.outline)
        if !river.paint.isEmpty, let reach = water.reach { river.paint.apply(to: &cut, within: reach) }
        RiverScenery.add(river, to: &cut, through: ground.land)
        return cut
    }

    private static func outline(along course: [RiverPlace], brush: LandBrush) -> CGPath {
        let outline = CGMutablePath()
        let widest = course.map(\.brush.width).max() ?? brush.width
        let sections = course.indices.map { section(at: $0, of: course) }
        for start in stride(from: 0, to: max(sections.count - 1, 0), by: pieceLength) {
            let piece = sections[start...min(start + pieceLength, sections.count - 1)]
            outline.addPath(Coastline.roughen(smooth(piece), brush: brush, widest: widest) { nearestBrush(to: $0, in: piece) })
        }
        return outline
    }

    /// Roughening can fold a bank over itself, which leaves specks of land in the water. This drops
    /// shapes that small from an outline of straight lines.
    private static func withoutSpecks(_ outline: CGPath) -> CGPath {
        let clean = CGMutablePath()
        var shape: [CGPoint] = []
        outline.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint:
                shape = [element.pointee.points[0]]
            case .addLineToPoint:
                shape.append(element.pointee.points[0])
            case .closeSubpath:
                let area = zip(shape, shape.dropFirst() + shape.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y } / 2
                guard abs(area) > 6 else { return }
                clean.addLines(between: shape)
                clean.closeSubpath()
            default:
                break
            }
        }
        return clean
    }

    private static func section(at index: Int, of course: [RiverPlace]) -> Section {
        let place = course[index]
        let before = course[max(index - 1, 0)].point
        let after = course[min(index + 1, course.count - 1)].point
        let size = max(hypot(after.x - before.x, after.y - before.y), 0.0001) * 2
        let across = CGPoint(x: -(after.y - before.y) / size * place.brush.width, y: (after.x - before.x) / size * place.brush.width)
        return Section(
            place: place,
            left: CGPoint(x: place.point.x - across.x, y: place.point.y - across.y),
            right: CGPoint(x: place.point.x + across.x, y: place.point.y + across.y)
        )
    }

    /// How wide and rough-banked the river is at the place in a piece nearest a point on its bank.
    private static func nearestBrush(to point: CGPoint, in piece: ArraySlice<Section>) -> LandBrush {
        var nearest = (distance: Double.infinity, brush: LandBrush())
        for section in piece {
            let (x, y) = (section.place.point.x - point.x, section.place.point.y - point.y)
            let distance = x * x + y * y
            if distance < nearest.distance { nearest = (distance, section.place.brush) }
        }
        return nearest.brush
    }

    // MARK: Smooth banks

    /// The outline of a piece of the river, rounded at both ends, before it's roughened.
    private static func smooth(_ piece: ArraySlice<Section>) -> CGPath {
        let path = CGMutablePath()
        var lastRound: CGPoint?

        /// Skips any so near the last that it would hardly show, as merging many is slow.
        func round(at place: RiverPlace) {
            if let lastRound, lastRound.distance(to: place.point) < place.brush.width * 0.15 { return }
            lastRound = place.point
            addRound(at: place, to: path)
        }

        var start = piece.startIndex
        while start < piece.endIndex - 1 {
            var end = start
            while end < piece.endIndex - 1, !turnsBack(from: piece[end], to: piece[end + 1]) { end += 1 }
            if end > start {
                path.addLines(between: piece[start...end].map(\.left) + piece[start...end].reversed().map(\.right))
                path.closeSubpath()
            }
            // The outside of a turn too sharp for its banks is rounded like an end.
            round(at: piece[start].place)
            round(at: piece[end].place)
            start = max(end, start + 1)
        }
        if let last = piece.last { addRound(at: last.place, to: path) }
        return path.normalized().flattened(threshold: 0.2)
    }

    /// Whether the river turns so sharply that the bank inside the turn runs backwards.
    private static func turnsBack(from first: Section, to second: Section) -> Bool {
        let (a, b) = (first.place.point, second.place.point)
        func isBackwards(_ from: CGPoint, _ to: CGPoint) -> Bool {
            (to.x - from.x) * (b.x - a.x) + (to.y - from.y) * (b.y - a.y) <= 0
        }
        return isBackwards(first.left, second.left) || isBackwards(first.right, second.right)
    }

    private static func addRound(at place: RiverPlace, to path: CGMutablePath) {
        let half = place.brush.width / 2
        path.move(to: CGPoint(x: place.point.x + half, y: place.point.y))
        // Wound the same way as the banks, so neither cancels the other out.
        path.addArc(center: place.point, radius: half, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
        path.closeSubpath()
    }
}
