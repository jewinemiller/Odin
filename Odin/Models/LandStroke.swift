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
    static let meanders: ClosedRange<Double> = 0...2
    static let widenings: ClosedRange<Double> = 0...80

    /// From 0, following its path closely, through 1, winding in wide bends and straying from the
    /// path, to 2, doubling back on itself.
    var meander = 0.4
    /// How much wider than its brush it gets by the end of its last segment, in the map page's points.
    var widening = 0.0
    /// From 0, widening steadily all along the segment, to 1, suddenly at its end.
    var wideningSpeed = 0.0
    /// From 0, no streams joining it, to 1, as many as fit.
    var tributaries = 0.0
    /// From 0, short, to 1, long.
    var tributaryLength = 0.4
    /// From 0, a single mouth, to 1, a wide fan of channels.
    var delta = 0.0
    /// Whether it flows to the first point set for it rather than from it.
    var isReversed = false
    /// Picks this river's bends from all it could have, so they hold still while it's adjusted.
    var seed = 0
    /// What's set for single segments, by the point each starts at. Those past the end of the list
    /// have nothing of their own; use `segment(_:)` and `changeSegment(_:_:)`.
    private(set) var segments: [RiverSegment] = []
}

/// What's set for the stretch of a river between two of its points. Anything nil follows the river.
/// Any setting added must be optional too, so rivers saved without it can still be read.
struct RiverSegment: Codable, Equatable, Sendable {
    var width: Double?
    var roughness: Double?
    var meander: Double?
    var widening: Double?
    var wideningSpeed: Double?
    var tributaries: Double?
    var tributaryLength: Double?
    /// Picks the segment's own bends. The two halves of a split segment share it, and so stay one run.
    var seed: Int?

    var isPlain: Bool {
        var settings = self
        settings.seed = nil
        return settings == RiverSegment()
    }
}

extension RiverStyle {
    /// Reads a river saved by any version of the app. One saved before a setting was added has it
    /// off, so it looks as it did; without this the whole map couldn't be read.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            meander: try saved.decode(Double.self, forKey: .meander),
            widening: try saved.decodeIfPresent(Double.self, forKey: .widening) ?? 0,
            wideningSpeed: try saved.decodeIfPresent(Double.self, forKey: .wideningSpeed) ?? 0,
            tributaries: try saved.decodeIfPresent(Double.self, forKey: .tributaries) ?? 0,
            tributaryLength: try saved.decodeIfPresent(Double.self, forKey: .tributaryLength) ?? 0.4,
            delta: try saved.decodeIfPresent(Double.self, forKey: .delta) ?? 0,
            isReversed: try saved.decodeIfPresent(Bool.self, forKey: .isReversed) ?? false,
            seed: try saved.decode(Int.self, forKey: .seed),
            segments: try saved.decodeIfPresent([RiverSegment].self, forKey: .segments) ?? []
        )
    }

    var hasBranches: Bool { delta > 0 || tributaries > 0 || segments.contains { ($0.tributaries ?? 0) > 0 } }

    func segment(_ index: Int) -> RiverSegment {
        segments.indices.contains(index) ? segments[index] : RiverSegment()
    }

    mutating func changeSegment(_ index: Int, _ change: (inout RiverSegment) -> Void) {
        while segments.count <= index { segments.append(RiverSegment()) }
        change(&segments[index])
        dropPlainEnd()
    }

    /// Splits a segment in two alike, for a point set within it. Only the half downstream widens.
    mutating func splitSegment(_ index: Int) {
        guard segments.indices.contains(index) else { return }
        segments.insert(segments[index], at: index)
        segments[isReversed ? index + 1 : index].widening = nil
    }

    /// The segment that ends at the river's mouth, of a river with so many.
    func lastSegment(of count: Int) -> Int { isReversed ? 0 : count - 1 }

    /// How much a segment widens. The river's own widening is for its last segment only.
    func widening(ofSegment index: Int, of count: Int) -> Double {
        segment(index).widening ?? (index == lastSegment(of: count) ? widening : 0)
    }

    func wideningSpeed(ofSegment index: Int) -> Double { segment(index).wideningSpeed ?? wideningSpeed }

    /// Joins the segments either side of a point being removed. The first of them sets how it looks.
    mutating func removePoint(_ index: Int, of count: Int) {
        let segment = index == count - 1 ? index - 1 : index
        guard segments.indices.contains(segment) else { return }
        segments.remove(at: segment)
        dropPlainEnd()
    }

    mutating func clearSegments() { segments = [] }

    private mutating func dropPlainEnd() {
        while segments.last?.isPlain == true { segments.removeLast() }
    }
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
        self.init(brush: brush)
        // Every point is kept, however close, as segments go by their number.
        self.points = points.map(Self.rounded)
        self.river = river
        erases = true
    }

    /// Whether it takes land away rather than adding it.
    var isEraser: Bool { erases ?? false }

    /// Adds a point, skipping any too close to the last to matter.
    mutating func add(_ point: CGPoint) {
        let spacing = max(brush.width * 0.05, 1)
        if let last = points.last, hypot(point.x - last.x, point.y - last.y) < spacing { return }
        points.append(Self.rounded(point))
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
