import CoreGraphics
import Foundation

/// How the land brush draws: how wide, and how jagged a coast it leaves.
struct LandBrush: Codable, Equatable, Sendable {
    static let widths: ClosedRange<Double> = 6...160

    /// In the map page's points.
    var width: Double = 50
    /// From 0, a smooth coast, to 1, the most jagged.
    var roughness: Double = 0.5
}

/// How a river finds its way between the points set for it. Its width and the roughness of its
/// banks are its stroke's brush.
struct RiverStyle: Codable, Equatable, Sendable {
    static let widths: ClosedRange<Double> = 2...40

    /// From 0, following its path closely, to 1, looping back on itself and leaving oxbow lakes.
    var meander = 0.4
    /// How far it strays from the path set for it, from 0 to 1.
    var deviation = 0.3
    /// Picks this river's bends from all it could have, so they hold still while it's adjusted.
    var seed = 0
}

/// One stroke of the land brush or the eraser, or a river. Only its path and brush are saved; the coast is worked out from
/// them by `Coastline`, always the same way.
struct LandStroke: Codable, Equatable, Sendable {
    var brush: LandBrush
    /// Where the middle of the brush went, or the points a river was set to pass, in the map page's points.
    private(set) var points: [CGPoint] = []
    /// Nil on strokes saved before there was an eraser.
    private var erases: Bool?
    /// Set when it's a river, which cuts through the land.
    private(set) var river: RiverStyle?

    init(brush: LandBrush, isEraser: Bool = false) {
        self.brush = brush
        erases = isEraser
    }

    init(brush: LandBrush, points: [CGPoint]) {
        self.init(brush: brush)
        points.forEach { add($0) }
    }

    init(river: RiverStyle, brush: LandBrush, through points: [CGPoint]) {
        self.init(brush: brush, points: points)
        self.river = river
        erases = true
    }

    /// Whether it takes land away rather than adding it.
    var isEraser: Bool { erases ?? false }

    /// Adds a point, skipping any too close to the last to matter.
    mutating func add(_ point: CGPoint) {
        let spacing = max(brush.width * 0.05, 1)
        if let last = points.last, hypot(point.x - last.x, point.y - last.y) < spacing { return }
        // Hundredths are finer than can be seen, and keep the saved map small.
        points.append(CGPoint(x: (point.x * 100).rounded() / 100, y: (point.y * 100).rounded() / 100))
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
