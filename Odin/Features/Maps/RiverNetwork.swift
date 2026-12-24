import CoreGraphics
import Foundation

/// A river and its branches, with where each really runs.
struct RiverNetwork {
    /// The river, then its branches, each starting where it leaves the channel it branches from.
    let channels: [RiverChannel]
    /// Every place along each of those channels.
    let courses: [[RiverPlace]]
    /// Where each channel's islands lie, in the order it has them; nil for any that don't fit.
    let islands: [[PlacedIsland?]]

    init(_ channels: [RiverChannel]) {
        var joined: [RiverChannel] = []
        var courses: [[RiverPlace]] = []
        var islands: [[PlacedIsland?]] = []
        for var channel in channels {
            if let origin = channel.origin, courses.indices.contains(origin.channel), let place = Self.place(at: origin.mark, in: courses[origin.channel]) {
                channel.points[0] = place.point
            }
            joined.append(channel)
            let course = RiverCourse.places(through: channel.points, brush: channel.brush, style: channel.style)
            let placed = channel.islands.map { PlacedIsland($0, in: course, isReversed: channel.style.isReversed) }
            islands.append(placed)
            courses.append(placed.compactMap(\.self).parting(course))
        }
        self.channels = joined
        self.courses = courses
        self.islands = islands
    }

    /// The nearest place to a point on any of its channels.
    func nearest(to point: CGPoint) -> (channel: Int, place: RiverPlace)? {
        courses.enumerated()
            .compactMap { channel, course in Self.nearest(to: point, in: course).map { (channel, $0) } }
            .min { $0.1.point.distance(to: point) < $1.1.point.distance(to: point) }
    }

    /// The nearest island within reach of a point, on any of its channels.
    func island(near point: CGPoint, reach: Double) -> (channel: Int, index: Int)? {
        let near = islands.enumerated().flatMap { channel, placed in
            placed.enumerated().compactMap { index, island in island.map { (channel: channel, index: index, distance: $0.distance(to: point)) } }
        }
        guard let nearest = near.min(by: { $0.distance < $1.distance }), nearest.distance <= reach else { return nil }
        return (nearest.channel, nearest.index)
    }

    static func nearest(to point: CGPoint, in course: [RiverPlace]) -> RiverPlace? {
        course.min { $0.point.distance(to: point) < $1.point.distance(to: point) }
    }

    /// Where the river passes each point set for a channel. It strays from them as it meanders.
    func anchors(of channel: Int) -> [CGPoint] {
        channels[channel].points.indices.compactMap { Self.place(at: Double($0), in: courses[channel])?.point }
    }

    /// The way a channel flows at a place on it.
    func flow(of channel: Int, at place: RiverPlace) -> CGVector {
        let course = courses[channel]
        let index = course.firstIndex { $0.mark >= place.mark } ?? course.count - 1
        let before = course[max(index - 15, 0)].point
        let after = course[min(index + 15, course.count - 1)].point
        let size = max(before.distance(to: after), 0.0001) * (channels[channel].style.isReversed ? -1 : 1)
        return CGVector(dx: (after.x - before.x) / size, dy: (after.y - before.y) / size)
    }

    static func place(at mark: Double, in course: [RiverPlace]) -> RiverPlace? {
        course.first { $0.mark >= mark } ?? course.last
    }
}

extension CGPoint {
    func distance(to point: CGPoint) -> Double { hypot(point.x - x, point.y - y) }
}
