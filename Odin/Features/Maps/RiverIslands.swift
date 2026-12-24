import CoreGraphics
import Foundation

/// What's been drawn and erased within a river: strokes of the land brush and the eraser, and the
/// land and water they leave.
struct RiverIslands {
    static let brushWidths: ClosedRange<Double> = 0.5...40

    private(set) var strokes: [LandStroke] = []
    private var land: CGPath = CGMutablePath()
    private var water: CGPath = CGMutablePath()

    init(_ strokes: [LandStroke] = []) { strokes.forEach { draw($0) } }

    var isEmpty: Bool { strokes.isEmpty }

    mutating func draw(_ stroke: LandStroke) {
        strokes.append(stroke)
        let outline = Coastline.outline(of: stroke)
        land = stroke.isEraser ? land.subtracting(outline) : land.union(outline)
        water = stroke.isEraser ? water.union(outline) : water.subtracting(outline)
    }

    func hasLand(at point: CGPoint) -> Bool { land.contains(point) }

    /// Adds what's drawn to some land with the river cut through it. Nothing reaches beyond `reach`.
    func applied(to cut: CGPath, within reach: CGPath) -> CGPath {
        cut.subtracting(water.intersection(reach)).union(land.intersection(reach))
    }

    /// The same islands once the river they're in is reshaped: each goes where its stretch of the
    /// river went. `isRenumbered` when the river's points are numbered anew.
    func carried(from old: RiverNetwork, to new: RiverNetwork, isRenumbered: Bool) -> RiverIslands {
        func carry(_ points: [CGPoint]) -> [CGPoint] {
            guard !points.isEmpty, let channel = old.nearest(to: points[points.count / 2])?.channel, old.channels[channel] != new.channels[channel] else { return points }
            var (from, to) = (CourseWalk(old.courses[channel]), CourseWalk(new.courses[channel]))
            return points.map { point in
                let index = from.nearest(to: point)
                let start = from.frame(at: index)
                let end = isRenumbered ? to.frame(at: to.nearest(to: start.point)) : to.frame(atMark: old.courses[channel][index].mark)
                return end.onPage(start.local(point))
            }
        }
        var carried = self
        carried.strokes = strokes.map { $0.moved(carry) }
        carried.land = Self.moved(land, by: carry)
        carried.water = Self.moved(water, by: carry)
        return carried
    }

    /// A path of straight-lined shapes, each with its points moved.
    private static func moved(_ path: CGPath, by move: ([CGPoint]) -> [CGPoint]) -> CGPath {
        let moved = CGMutablePath()
        var shape: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint:
                shape = [element.pointee.points[0]]
            case .addLineToPoint:
                shape.append(element.pointee.points[0])
            case .closeSubpath:
                moved.addLines(between: move(shape))
                moved.closeSubpath()
            default:
                break
            }
        }
        return moved
    }
}

/// Finds places along a river's course for points that follow one another, so each is looked for
/// only near the last.
private struct CourseWalk {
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
        var (low, high) = (0, course.count - 1)
        while low < high {
            let middle = (low + high) / 2
            if course[middle].mark < mark { low = middle + 1 } else { high = middle }
        }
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
