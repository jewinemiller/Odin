import CoreGraphics
import Foundation

/// Finds places along a river's course for points that follow one another, so each is looked for
/// only near the last.
struct CourseWalk {
    /// A place on the course, and points as seen from there: x along the river and y across it.
    struct Frame {
        let point: CGPoint
        let along: CGVector

        func local(_ page: CGPoint) -> CGPoint {
            let (x, y) = (page.x - point.x, page.y - point.y)
            return CGPoint(x: x * along.dx + y * along.dy, y: y * along.dx - x * along.dy)
        }

        func onPage(_ local: CGPoint) -> CGPoint {
            CGPoint(x: point.x + along.dx * local.x - along.dy * local.y, y: point.y + along.dy * local.x + along.dx * local.y)
        }
    }

    private static let reach = 40
    private let course: [RiverPlace]
    private var last: Int?

    init(_ course: [RiverPlace]) { self.course = course }

    /// The course's place at a mark.
    func index(atMark mark: Double) -> Int {
        var (low, high) = (0, course.count - 1)
        while low < high {
            let middle = (low + high) / 2
            if course[middle].mark < mark { low = middle + 1 } else { high = middle }
        }
        return low
    }

    mutating func nearest(to point: CGPoint) -> Int {
        let near = last.map { max($0 - Self.reach, 0)..<min($0 + Self.reach + 1, course.count) } ?? course.indices
        var best = (index: near.lowerBound, distance: Double.infinity)
        for index in near {
            let distance = course[index].point.distance(to: point)
            if distance < best.distance { best = (index, distance) }
        }
        last = best.index
        return best.index
    }

    func frame(at index: Int) -> Frame { Frame(point: course[index].point, along: direction(at: index)) }

    /// Between two places of the course if need be, so that what's carried along doesn't jump.
    func frame(atMark mark: Double) -> Frame {
        let low = index(atMark: mark)
        let (a, b) = (course[max(low - 1, 0)], course[low])
        let part = b.mark > a.mark ? min(max((mark - a.mark) / (b.mark - a.mark), 0), 1) : 1
        let point = CGPoint(x: a.point.x + (b.point.x - a.point.x) * part, y: a.point.y + (b.point.y - a.point.y) * part)
        return Frame(point: point, along: direction(at: low))
    }

    /// The way the river runs over a stretch as long as it's wide, so small bends don't twist what's in it.
    private func direction(at index: Int) -> CGVector {
        let reach = max(Int(course[index].brush.width), 8)
        let (before, after) = (course[max(index - reach, 0)].point, course[min(index + reach, course.count - 1)].point)
        let size = max(before.distance(to: after), 0.0001)
        return CGVector(dx: (after.x - before.x) / size, dy: (after.y - before.y) / size)
    }
}
