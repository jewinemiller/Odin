import CoreGraphics
import Foundation

/// How the land brush draws: how wide, and how jagged a coast it leaves.
struct LandBrush: Codable, Equatable, Sendable {
    static let widths: ClosedRange<Double> = 0.5...160

    /// In the map page's points.
    var width: Double = 50
    /// From 0, a smooth coast, to 1, the most jagged.
    var roughness: Double = 0.5
}

/// One stroke of the land brush or the eraser, or a river. Only its path and brush are saved; the coast is worked out from
/// them by `Coastline`, always the same way.
struct LandStroke: Codable, Equatable, Sendable {
    /// What a stroke drawn on a river leaves, other than land.
    enum Material: String, Codable, Sendable {
        case sand, lake, marsh, rapids
    }

    var brush: LandBrush
    /// Where the middle of the brush went, or the points a river was set to pass, in the map page's points.
    private(set) var points: [CGPoint] = []
    /// Nil on strokes saved before there was an eraser.
    private var erases: Bool?
    /// Set when it's a river, which cuts through the land.
    private(set) var river: RiverStyle?
    /// The branches of a river. Nil on those saved before there were any.
    private var branches: [RiverChannel]?
    /// What's drawn on a river, on top of it. Nil when there's nothing. (There were only islands at first.)
    private var islandStrokes: [LandStroke]?
    /// Those of a river itself; its branches have their own.
    private var falls: [Double]?
    private var outflow: CGVector?
    /// Nil for land and the eraser.
    private(set) var material: Material?

    init(brush: LandBrush, isEraser: Bool = false, material: Material? = nil) {
        self.brush = brush
        self.material = material
        erases = isEraser
    }

    init(brush: LandBrush, points: [CGPoint]) {
        self.init(brush: brush)
        points.forEach { add($0) }
    }

    /// A river with its branches and what's drawn in it.
    init(river: RiverChannel, branches: [RiverChannel] = [], paint: [LandStroke] = []) {
        self.init(brush: river.brush, isEraser: true)
        // Every point is kept, however close, as segments go by their number.
        points = river.points.map(Self.rounded)
        self.river = river.style
        falls = river.falls
        outflow = river.outflow
        if !paint.isEmpty { islandStrokes = paint }
        guard !branches.isEmpty else { return }
        self.branches = branches.map { branch in
            var branch = branch
            branch.points = branch.points.map(Self.rounded)
            return branch
        }
    }

    /// The river itself and then its branches; none for anything else.
    var channels: [RiverChannel] {
        guard let river else { return [] }
        return [RiverChannel(points: points, brush: brush, style: river, falls: falls, outflow: outflow)] + (branches ?? [])
    }

    var paint: [LandStroke] { islandStrokes ?? [] }

    /// Whether it takes land away rather than adding it.
    var isEraser: Bool { erases ?? false }

    /// Adds a point, skipping any too close to the last to matter.
    mutating func add(_ point: CGPoint) {
        let spacing = max(brush.width * 0.05, min(brush.width / 6, 1))
        if let last = points.last, hypot(point.x - last.x, point.y - last.y) < spacing { return }
        points.append(Self.rounded(point))
    }

    /// The same stroke with its points moved.
    func moved(_ move: ([CGPoint]) -> [CGPoint]) -> LandStroke {
        var moved = self
        moved.points = move(points).map(Self.rounded)
        return moved
    }

    /// Hundredths are finer than can be seen, and keep the saved map small.
    private static func rounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x * 100).rounded() / 100, y: (point.y * 100).rounded() / 100)
    }
}

extension WorldMap {
    /// The strokes of land in `data` (none when nil), or nil when the data can't be read.
    static func land(from data: Data?) -> [LandStroke]? {
        guard let data else { return [] }
        return try? JSONDecoder().decode([LandStroke].self, from: data)
    }

    /// Saves the map's land; with none left it counts as blank.
    func setLand(_ strokes: [LandStroke]) {
        landData = strokes.isEmpty ? nil : try? JSONEncoder().encode(strokes)
        updatedAt = Date()
    }
}
