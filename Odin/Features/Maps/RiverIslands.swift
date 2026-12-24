import CoreGraphics
import Foundation

/// What of an island a finger has hold of: the island itself, the handle that sets its size, or one
/// of the points of its edge.
enum IslandGrip {
    case body
    case size
    case edge(Int)
}

/// An island where it really lies: turned to the way its channel runs there.
struct PlacedIsland {
    let island: RiverIsland
    /// All round its shore, before that's roughened.
    let shore: [CGPoint]
    /// The same as it's seen, roughened, and the points that shape it.
    let outline: [CGPoint]
    let edge: [CGPoint]
    /// How much water there is at least between it and a bank, which gives way only where there's
    /// less. An island wider than the river has more, so the river really flows round it.
    let passage: Double
    /// The place on its channel it's kept by.
    let place: RiverPlace
    private let course: [RiverPlace]
    private let frame: Frame

    /// Nil when the channel or the island has too few points to be one.
    init?(_ island: RiverIsland, in course: [RiverPlace], brush: LandBrush) {
        guard course.count > 1, island.edge.count > 2 else { return nil }
        let index = course.firstIndex { $0.mark >= island.mark } ?? course.count - 1
        let frame = Frame(course, at: index).moved(across: island.offset)
        self.island = island
        self.course = course
        self.frame = frame
        let place = course[index]
        self.place = place
        let shore = Self.smooth(island.edge)
        self.shore = shore.map(frame.onPage)

        let widest = course.map(\.brush.width).max() ?? brush.width
        func roughened(_ points: [CGPoint]) -> [CGPoint] { Coastline.roughened(points.map(frame.onPage), brush: brush, widest: widest, local: place.brush) }
        outline = roughened(shore)
        edge = roughened(island.edge)

        let least = Self.passage(of: place.brush.width)
        let across = (shore.map(\.y).max() ?? 0) - (shore.map(\.y).min() ?? 0)
        let excess = min(max((across / place.brush.width - 1) / 1.5, 0), 1)
        passage = least + max(place.brush.width * 0.55 - least, 0) * excess
    }

    /// The least water beside an island in a river so wide.
    fileprivate static func passage(of width: Double) -> Double { min(max(width * 0.28, 2.4), 8) }

    // MARK: Touching

    /// How far outside the island a point is; 0 on it.
    func distance(to point: CGPoint) -> Double {
        let path = CGMutablePath()
        path.addLines(between: outline)
        path.closeSubpath()
        return path.contains(point) ? 0 : outline.map { $0.distance(to: point) }.min() ?? .infinity
    }

    /// The end of the island the handle for its size is off.
    var tip: CGPoint { outline.max { frame.local($0).x < frame.local($1).x } ?? place.point }

    /// Just past the tip, by the same distance on screen at any zoom.
    func sizeHandle(zoom: Double) -> CGPoint {
        CGPoint(x: tip.x + frame.along.dx * 24 / zoom, y: tip.y + frame.along.dy * 24 / zoom)
    }

    /// Whether the points of its edge are far enough apart on screen to be picked up.
    func canReshape(zoom: Double) -> Bool {
        let round = zip(edge, edge.dropFirst() + edge.prefix(1)).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        return round / Double(edge.count) * zoom > 24
    }

    /// The island once a grip on it is dragged from one place to another.
    func dragged(_ grip: IslandGrip, from start: CGPoint, to end: CGPoint) -> RiverIsland {
        let drag = CGVector(dx: end.x - start.x, dy: end.y - start.y)
        var changed = island
        switch grip {
        case .body:
            changed.settle(near: CGPoint(x: frame.point.x + drag.dx, y: frame.point.y + drag.dy), in: course)
        case .size:
            let length = max(frame.local(tip).x, 1)
            let pull = drag.dx * frame.along.dx + drag.dy * frame.along.dy
            let size = island.edge.map { hypot($0.x, $0.y) }.max() ?? 1
            let scale = min(max((length + pull) / length, 3 / size), 300 / size)
            changed.edge = island.edge.map { CGPoint(x: $0.x * scale, y: $0.y * scale) }
        case .edge(let index):
            let point = frame.onPage(island.edge[index])
            changed.edge[index] = frame.local(CGPoint(x: point.x + drag.dx, y: point.y + drag.dy))
        }
        return changed
    }

    // MARK: Shape

    /// A smooth closed line through the points of an edge.
    fileprivate static func smooth(_ edge: [CGPoint]) -> [CGPoint] {
        let count = edge.count
        return edge.indices.flatMap { index in
            (0..<10).map { step in
                CGPoint.between(edge[(index + count - 1) % count], edge[index], edge[(index + 1) % count], edge[(index + 2) % count], at: Double(step) / 10)
            }
        }
    }

    /// Directions at a place on a course, and points as seen from there: x along it and y across.
    fileprivate struct Frame {
        var point: CGPoint
        let along: CGVector
        var across: CGVector { CGVector(dx: -along.dy, dy: along.dx) }

        init(_ course: [RiverPlace], at index: Int) {
            // Over a stretch either side, so an island doesn't twitch round with every small bend.
            let reach = max(Int(course[index].brush.width), 8)
            let (before, after) = (course[max(index - reach, 0)].point, course[min(index + reach, course.count - 1)].point)
            let size = max(before.distance(to: after), 0.0001)
            point = course[index].point
            along = CGVector(dx: (after.x - before.x) / size, dy: (after.y - before.y) / size)
        }

        func moved(across offset: Double) -> Frame {
            var frame = self
            frame.point = onPage(CGPoint(x: 0, y: offset))
            return frame
        }

        func onPage(_ local: CGPoint) -> CGPoint {
            CGPoint(x: point.x + along.dx * local.x + across.dx * local.y, y: point.y + along.dy * local.x + across.dy * local.y)
        }

        func local(_ page: CGPoint) -> CGPoint {
            let (x, y) = (page.x - point.x, page.y - point.y)
            return CGPoint(x: x * along.dx + y * along.dy, y: x * across.dx + y * across.dy)
        }
    }
}

// MARK: - Making islands

extension RiverIsland {
    /// An island drawn round its edge with a finger. A line rather than a loop gives a natural
    /// island as long as it, and a tap one of a size to suit the river.
    init?(drawn line: [CGPoint], in course: [RiverPlace], isReversed: Bool, seed: Int) {
        guard let first = line.first, course.count > 1 else { return nil }
        let (xs, ys) = (line.map(\.x), line.map(\.y))
        let (left, right, top, bottom) = (xs.min() ?? 0, xs.max() ?? 0, ys.min() ?? 0, ys.max() ?? 0)
        let middle = CGPoint(x: (left + right) / 2, y: (top + bottom) / 2)
        let across = hypot(right - left, bottom - top)
        guard across > 0, line.count > 4, Self.area(of: line) > across * across * 0.06 else {
            self.init(near: across > 0 ? middle : first, length: across > 0 ? across : nil, in: course, isReversed: isReversed, seed: seed)
            return
        }
        self.init(edge: Self.simplified(line), around: middle, in: course)
    }

    /// An island like those rivers make, no two alike: long or stubby, tapering, bowed, and uneven.
    private init(near point: CGPoint, length: Double?, in course: [RiverPlace], isReversed: Bool, seed: Int) {
        let index = Self.nearest(to: point, in: course)
        let river = course[index].brush.width
        let width = max(min((river - 2 * PlacedIsland.passage(of: river)) * 0.85, river * 0.4), 3.5)
        let stretch = 2 + 2.5 * Self.random(0, seed)
        let shape = Self.naturalEdge(length: length ?? width * stretch, width: length.map { min($0 / stretch, width * 1.6) } ?? width, seed: seed)

        // Laid along the river, so it follows a bend.
        let spacing = max(course[max(index - 1, 0)].point.distance(to: course[min(index + 1, course.count - 1)].point) / 2, 0.1)
        let edge = shape.map { place in
            let x = isReversed ? -place.x : place.x
            let steps = min(max(index + Int((x / spacing).rounded()), 0), course.count - 1)
            return PlacedIsland.Frame(course, at: steps).onPage(CGPoint(x: x - Double(steps - index) * spacing, y: place.y))
        }
        self.init(edge: edge, around: course[index].point, in: course)
        settle(near: point, in: course)
    }

    /// An edge on the page, kept by the nearest place on a course.
    private init(edge: [CGPoint], around middle: CGPoint, in course: [RiverPlace]) {
        let place = course[Self.nearest(to: middle, in: course)]
        var frame = PlacedIsland.Frame(course, at: Self.nearest(to: middle, in: course))
        frame.point = middle
        self.init(mark: place.mark, edge: edge.map(frame.local))
        settle(near: middle, in: course)
    }

    /// Moves it as near a point as it can be while staying in the river. If it's too big to fit it
    /// can still go to either side, and the bank there gives way.
    fileprivate mutating func settle(near point: CGPoint, in course: [RiverPlace]) {
        let index = Self.nearest(to: point, in: course)
        let width = course[index].brush.width
        let shore = PlacedIsland.smooth(edge).map(\.y)
        let room = max(width / 2 - PlacedIsland.passage(of: width), 0)
        let limits = [room - (shore.max() ?? 0), -room - (shore.min() ?? 0)]
        mark = course[index].mark
        offset = min(max(PlacedIsland.Frame(course, at: index).local(point).y, limits.min() ?? 0), limits.max() ?? 0)
    }

    private static func nearest(to point: CGPoint, in course: [RiverPlace]) -> Int {
        course.indices.min { course[$0].point.distance(to: point) < course[$1].point.distance(to: point) } ?? 0
    }

    /// From 0 to 1, fixed for each purpose.
    private static func random(_ purpose: Int, _ seed: Int) -> Double { (MapNoise.value(purpose, 7, seed) + 1) / 2 }

    /// The edge of a natural island about its middle, with its river flowing along x.
    static func naturalEdge(length: Double, width: Double, seed: Int) -> [CGPoint] {
        // Mostly fuller at the end the river meets first, with a tail behind.
        let taper = -0.65 + 0.95 * random(1, seed)
        let bow = (random(2, seed) - 0.5) * 0.9
        let count = 8
        return (0..<count).map { index in
            let angle = (Double(index) + 0.5 * (random(10 + index, seed) - 0.5)) / Double(count) * 2 * .pi
            let (x, y) = (cos(angle), sin(angle))
            let uneven = 0.65 + 0.55 * random(30 + index, seed)
            return CGPoint(x: x * length / 2, y: (y * (1 + taper * x) * uneven + bow * (0.5 - x * x)) * width / 2)
        }
    }

    // MARK: Drawn edges

    private static func area(of loop: [CGPoint]) -> Double {
        abs(zip(loop, loop.dropFirst() + loop.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }) / 2
    }

    /// The few points of a drawn loop that give it its shape.
    private static func simplified(_ loop: [CGPoint]) -> [CGPoint] {
        guard let first = loop.first, let far = loop.indices.max(by: { loop[$0].distance(to: first) < loop[$1].distance(to: first) }) else { return loop }
        let size = loop[far].distance(to: first)
        var tolerance = size * 0.03
        while true {
            let edge = simplified(loop[...far], tolerance: tolerance).dropLast() + simplified(loop[far...] + [first], tolerance: tolerance).dropLast()
            if edge.count <= 14 { return edge.count > 3 ? Array(edge) : stride(from: 0, to: loop.count, by: max(loop.count / 6, 1)).map { loop[$0] } }
            tolerance *= 1.3
        }
    }

    /// Drops points within a distance of the line between those kept (Ramer–Douglas–Peucker).
    private static func simplified(_ line: ArraySlice<CGPoint>, tolerance: Double) -> [CGPoint] {
        guard let first = line.first, let last = line.last, line.count > 2 else { return Array(line) }
        let length = first.distance(to: last)
        func distance(_ point: CGPoint) -> Double {
            guard length > 0.001 else { return point.distance(to: first) }
            return abs((last.x - first.x) * (first.y - point.y) - (first.x - point.x) * (last.y - first.y)) / length
        }
        guard let split = line.indices.max(by: { distance(line[$0]) < distance(line[$1]) }), distance(line[split]) > tolerance,
              split > line.startIndex, split < line.endIndex - 1 else { return [first, last] }
        return simplified(line[...split], tolerance: tolerance).dropLast() + simplified(line[split...], tolerance: tolerance)
    }
}
