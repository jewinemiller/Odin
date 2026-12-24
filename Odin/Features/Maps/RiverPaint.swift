import CoreGraphics
import Foundation

/// What a touch does while drawing on a river.
enum RiverPaintTool: String, CaseIterable {
    case land = "Islands"
    case eraser = "Eraser"
    case sand = "Sand"
    case lake = "Lake"
    case marsh = "Marsh"
    case rapids = "Rapids"
    case waterfall = "Waterfall"
    case oxbow = "Oxbow Lake"

    /// Whether it's placed with a tap rather than drawn.
    var isPlaced: Bool { self == .waterfall || self == .oxbow }

    /// What it leaves; nil for land, and for what isn't drawn.
    var material: LandStroke.Material? {
        switch self {
        case .land, .eraser, .waterfall: nil
        case .sand: .sand
        case .lake, .oxbow: .lake
        case .marsh: .marsh
        case .rapids: .rapids
        }
    }
}

/// What's been drawn on a river: its strokes, and the areas of each material they leave.
struct RiverPaint {
    static let brushWidths: ClosedRange<Double> = 0.5...80

    private(set) var strokes: [LandStroke] = []
    private var land: CGPath = CGMutablePath()
    private var water: CGPath = CGMutablePath()
    private var sand: CGPath = CGMutablePath()
    private var marsh: CGPath = CGMutablePath()
    private(set) var lake: CGPath = CGMutablePath()
    private(set) var rapids: CGPath = CGMutablePath()
    /// Those of the marsh.
    private var reeds: CGPath = CGMutablePath()

    init(_ strokes: [LandStroke] = []) {
        strokes.forEach { lay($0) }
        reeds = RiverScenery.reeds(in: marsh)
    }

    var isEmpty: Bool { strokes.isEmpty }

    mutating func draw(_ stroke: LandStroke) {
        lay(stroke)
        if stroke.isEraser || stroke.material == .marsh || stroke.material == .lake { reeds = RiverScenery.reeds(in: marsh) }
    }

    /// Whatever is drawn takes the place of what it can't lie on or under.
    private mutating func lay(_ stroke: LandStroke) {
        strokes.append(stroke)
        let outline = Coastline.outline(of: stroke)
        func add(to path: inout CGPath) { path = path.union(outline) }
        func take(from path: inout CGPath) { if !path.isEmpty { path = path.subtracting(outline) } }
        switch stroke.material {
        case .sand:
            add(to: &sand)
            add(to: &water)
            take(from: &land)
        case .lake:
            add(to: &lake)
            take(from: &land)
            take(from: &sand)
            take(from: &marsh)
        case .marsh:
            add(to: &marsh)
        case .rapids:
            add(to: &rapids)
        case nil where stroke.isEraser:
            add(to: &water)
            take(from: &land)
            take(from: &sand)
            take(from: &lake)
            take(from: &marsh)
            take(from: &rapids)
        case nil:
            add(to: &land)
            take(from: &water)
            take(from: &lake)
        }
    }

    func hasLand(at point: CGPoint) -> Bool { land.contains(point) }

    /// Adds what's drawn to some ground the river has been cut through. Islands and sand go no
    /// further than `reach` and the river's lakes.
    func apply(to ground: inout MapGround, within reach: CGPath) {
        ground.coverScenery(with: lake)
        ground.land = ground.land.subtracting(water.intersection(reach)).subtracting(lake).union(land.intersection(reach))
        ground.add(sand.intersection(reach.union(lake)), to: .sand)
        ground.add(reeds, to: .reeds)
    }

    /// The same once the river is reshaped: what's in the river goes where its stretch of it went,
    /// while lakes and marshes are part of the land and stay. `isRenumbered` when the river's points
    /// are numbered anew.
    func carried(from old: RiverNetwork, to new: RiverNetwork, isRenumbered: Bool) -> RiverPaint {
        func carry(_ points: [CGPoint]) -> [CGPoint] {
            guard !points.isEmpty else { return points }
            let middle = points[points.count / 2]
            guard let (channel, place) = old.nearest(to: middle), old.channels[channel] != new.channels[channel],
                  place.point.distance(to: middle) < place.brush.width / 2 + 6 else { return points }
            var (from, to) = (CourseWalk(old.courses[channel]), CourseWalk(new.courses[channel]))
            return points.map { point in
                let index = from.nearest(to: point)
                let start = from.frame(at: index)
                let end = isRenumbered ? to.frame(at: to.nearest(to: start.point)) : to.frame(atMark: old.courses[channel][index].mark)
                return end.onPage(start.local(point))
            }
        }
        var carried = self
        carried.strokes = strokes.map { $0.material == .lake || $0.material == .marsh ? $0 : $0.moved(carry) }
        carried.land = Self.moved(land, by: carry)
        carried.water = Self.moved(water, by: carry)
        carried.sand = Self.moved(sand, by: carry)
        carried.rapids = Self.moved(rapids, by: carry)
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
