import CoreGraphics
import Foundation

/// What of an island a finger has hold of: the island itself, or a handle that sets its size.
enum IslandGrip {
    case body
    case length
    case width
}

/// An island where it really lies: along the course of its channel, following its bends, with water
/// down both sides.
struct PlacedIsland {
    let island: RiverIsland
    /// Down its middle, each as wide as the island is there.
    let places: [RiverPlace]
    /// How wide the river must be at each of those to pass on both sides.
    fileprivate let waterWidths: [Double]
    /// Where the first of those is in the channel's course.
    fileprivate let start: Int
    /// The channel's course with no islands in it.
    private let course: [RiverPlace]
    private let length: Double
    /// How far off the middle of the river it goes when it's right to one side.
    private let sway: Double

    /// Nil when the channel is too short to have any.
    init?(_ island: RiverIsland, in course: [RiverPlace], isReversed: Bool) {
        guard course.count > 8 else { return nil }
        let run = zip(course, course.dropFirst()).reduce(0) { $0 + $1.0.point.distance(to: $1.1.point) }
        let spacing = max(run / Double(course.count - 1), 0.01)
        let reach = min(max(Int(island.length / 2 / spacing), 2), (course.count - 1) / 2)
        let marked = course.firstIndex { $0.mark >= island.mark } ?? course.count - 1
        let middle = min(max(marked, reach), course.count - 1 - reach)

        var places: [RiverPlace] = []
        var waterWidths: [Double] = []
        var sway = 0.0
        for index in (middle - reach)...(middle + reach) {
            let river = course[index]
            let part = Double(index - middle + reach) / Double(reach * 2)
            let width = island.width * Self.fullness(at: isReversed ? 1 - part : part)
            let water = max(river.brush.width, width + river.brush.width * 0.84)
            let room = (water - width) / 2 - min(river.brush.width * 0.2, 6)
            if index == middle { sway = room }
            let across = Self.across(course, at: index)
            places.append(RiverPlace(
                point: CGPoint(x: river.point.x + across.dx * room * island.side, y: river.point.y + across.dy * room * island.side),
                brush: river.brush.widened(to: width),
                mark: river.mark,
                segment: river.segment
            ))
            waterWidths.append(water)
        }
        self.island = island
        self.places = places
        self.waterWidths = waterWidths
        self.course = course
        self.sway = sway
        start = middle - reach
        length = Double(reach * 2) * spacing
    }

    /// An island where a river is tapped, of a size to suit it there.
    init?(near point: CGPoint, in course: [RiverPlace], isReversed: Bool) {
        guard let place = RiverNetwork.nearest(to: point, in: course) else { return nil }
        let river = place.brush.width
        let width = min(max(river * 0.9, 8), 8 + river * 0.3)
        self.init(RiverIsland(mark: place.mark, length: width * 3, width: width), in: course, isReversed: isReversed)
        guard let middled = moved(to: point) else { return }
        self.init(middled, in: course, isReversed: isReversed)
    }

    /// How much of its width an island has part of the way down it: fullest towards the end the
    /// river meets first, with a longer tail behind.
    private static func fullness(at part: Double) -> Double { pow(max(sin(.pi * pow(part, 0.8)), 0), 0.8) }

    /// The way across a course at one of its places.
    private static func across(_ course: [RiverPlace], at index: Int) -> CGVector {
        let (before, after) = (course[max(index - 4, 0)].point, course[min(index + 4, course.count - 1)].point)
        let size = max(before.distance(to: after), 0.0001)
        return CGVector(dx: -(after.y - before.y) / size, dy: (after.x - before.x) / size)
    }

    // MARK: Touching

    private var middle: Int { places.count / 2 }

    /// How far outside the island a point is; 0 on it.
    func distance(to point: CGPoint) -> Double {
        places.map { max($0.point.distance(to: point) - $0.brush.width / 2, 0) }.min() ?? .infinity
    }

    /// Where the handle for its length or width is, just outside its edge by the same distance on
    /// screen at any zoom. The body's is its middle.
    func handle(_ grip: IslandGrip, zoom: Double) -> CGPoint {
        let from = edge(grip)
        let way = way(grip)
        let gap = grip == .body ? 0 : 16 / zoom
        return CGPoint(x: from.x + way.dx * gap, y: from.y + way.dy * gap)
    }

    /// Where a handle's line leaves the island.
    func edge(_ grip: IslandGrip) -> CGPoint {
        let place = places[grip == .length ? places.count - 1 : middle]
        guard grip == .width else { return place.point }
        let way = way(grip)
        return CGPoint(x: place.point.x + way.dx * place.brush.width / 2, y: place.point.y + way.dy * place.brush.width / 2)
    }

    /// The way a handle pulls.
    private func way(_ grip: IslandGrip) -> CGVector {
        let across = Self.across(course, at: start + (grip == .length ? places.count - 1 : middle))
        return grip == .length ? CGVector(dx: across.dy, dy: -across.dx) : across
    }

    /// All round its edge, before that's roughened.
    var rim: [CGPoint] {
        func side(_ sign: Double) -> [CGPoint] {
            places.indices.map { index in
                let (place, across) = (places[index], Self.across(course, at: start + index))
                let half = place.brush.width / 2 * sign
                return CGPoint(x: place.point.x + across.dx * half, y: place.point.y + across.dy * half)
            }
        }
        return side(1) + side(-1).reversed()
    }

    /// The island once a grip on it is dragged some way.
    func dragged(_ grip: IslandGrip, by drag: CGVector) -> RiverIsland {
        let way = way(grip)
        let pull = 2 * (drag.dx * way.dx + drag.dy * way.dy)
        var changed = island
        switch grip {
        case .body:
            let centre = edge(.body)
            return moved(to: CGPoint(x: centre.x + drag.dx, y: centre.y + drag.dy)) ?? island
        case .length:
            changed.length = min(max(length + pull, RiverIsland.lengths.lowerBound), RiverIsland.lengths.upperBound)
        case .width:
            changed.width = min(max(island.width + pull, RiverIsland.widths.lowerBound), RiverIsland.widths.upperBound)
        }
        return changed
    }

    /// The island moved along the river, and to either side of it, to be as near a point as it can.
    private func moved(to point: CGPoint) -> RiverIsland? {
        guard let index = course.indices.min(by: { course[$0].point.distance(to: point) < course[$1].point.distance(to: point) }) else { return nil }
        let (place, across) = (course[index], Self.across(course, at: index))
        let offset = (point.x - place.point.x) * across.dx + (point.y - place.point.y) * across.dy
        var moved = island
        moved.mark = place.mark
        // In a thin river the whole way across is a longer drag, so a finger's wobble doesn't show.
        moved.side = min(max(offset / max(sway, 12), -1), 1)
        return moved
    }
}

private extension LandBrush {
    /// This brush at another width. Wider, its banks are no more uneven than they were, or they
    /// could close the narrow water beside an island.
    func widened(to width: Double) -> LandBrush {
        LandBrush(width: width, roughness: roughness * min(self.width / max(width, 0.01), 1))
    }
}

extension [PlacedIsland] {
    /// A course, wide enough to pass on both sides of the islands in it.
    func parting(_ course: [RiverPlace]) -> [RiverPlace] {
        var course = course
        for island in self {
            for (index, water) in island.waterWidths.enumerated() {
                let place = course[island.start + index]
                guard water > place.brush.width else { continue }
                course[island.start + index] = RiverPlace(
                    point: place.point,
                    brush: place.brush.widened(to: water),
                    mark: place.mark,
                    segment: place.segment
                )
            }
        }
        return course
    }
}
