import CoreGraphics
import Foundation

/// One line of a river's water, set through points of its own: the river itself, or a branch of it,
/// which is set up in just the same way.
struct RiverChannel: Codable, Equatable, Sendable {
    /// Where a branch leaves another channel.
    struct Origin: Codable, Equatable, Sendable {
        /// The channel it leaves, which always comes before it in the river's list.
        var channel: Int
        /// How far through that channel's points it is (see `RiverStop`), so it stays joined however
        /// that is reshaped.
        var mark: Double
    }

    /// A branch's first point is its origin.
    var points: [CGPoint]
    /// How wide it is and how rough its banks are.
    var brush: LandBrush
    var style: RiverStyle
    /// Nil for the river itself.
    var origin: Origin?
    var islands: [RiverIsland] = []

    var segmentCount: Int { max(points.count - 1, 0) }
}

extension RiverChannel {
    /// Reads a branch saved by any version of the app.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            points: try saved.decode([CGPoint].self, forKey: .points),
            brush: try saved.decode(LandBrush.self, forKey: .brush),
            style: try saved.decode(RiverStyle.self, forKey: .style),
            origin: try saved.decodeIfPresent(Origin.self, forKey: .origin),
            islands: try saved.decodeIfPresent([RiverIsland].self, forKey: .islands) ?? []
        )
    }
}

/// An island in a river. A bank gives way only where the island would come too near it.
struct RiverIsland: Codable, Equatable, Sendable {
    /// How far through its channel's points it is (see `RiverStop`), so it stays in the river
    /// however that is reshaped.
    var mark: Double
    /// How far it is to one side of the middle of the river, in the map page's points.
    var offset = 0.0
    /// The points a smooth line round it passes through, about its middle: x along the river there
    /// and y across it.
    var edge: [CGPoint]
}

extension RiverIsland {
    /// Those of the first version, which all had one shape and a size.
    private enum FirstKeys: CodingKey {
        case length, width
    }

    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        let mark = try saved.decode(Double.self, forKey: .mark)
        guard let edge = try saved.decodeIfPresent([CGPoint].self, forKey: .edge) else {
            let first = try decoder.container(keyedBy: FirstKeys.self)
            let (length, width) = (try first.decode(Double.self, forKey: .length), try first.decode(Double.self, forKey: .width))
            self.init(mark: mark, edge: Self.naturalEdge(length: length, width: width, seed: Int(mark * 1000)))
            return
        }
        self.init(mark: mark, offset: try saved.decodeIfPresent(Double.self, forKey: .offset) ?? 0, edge: edge)
    }
}

/// How a river, or a branch of one, finds its way between the points set for it.
struct RiverStyle: Codable, Equatable, Sendable {
    static let widths: ClosedRange<Double> = 2...40
    static let meanders: ClosedRange<Double> = 0...2
    static let widenings: ClosedRange<Double> = 0...80

    /// From 0, following its path closely, through 1, winding in wide bends and straying from the
    /// path, to 2, doubling back on itself.
    var meander = 0.4
    /// From 0, the same width everywhere, to 1, much wider round its bends than along its straights.
    var widthVariation = 0.0
    /// How much wider than its brush it gets by the end of its last segment, in the map page's points.
    var widening = 0.0
    /// From 0, widening steadily all along the segment, to 1, suddenly at its end.
    var wideningSpeed = 0.0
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
    var widthVariation: Double?
    var widening: Double?
    var wideningSpeed: Double?
    /// Picks the segment's own bends. The two halves of a split segment share it, and so stay one run.
    var seed: Int?

    var isPlain: Bool { width == nil && roughness == nil && meander == nil && widthVariation == nil && widening == nil && wideningSpeed == nil }
}

extension RiverStyle {
    /// Reads a river saved by any version of the app. One saved before a setting was added has it
    /// off, so it looks as it did; without this the whole map couldn't be read.
    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            meander: try saved.decode(Double.self, forKey: .meander),
            widthVariation: try saved.decodeIfPresent(Double.self, forKey: .widthVariation) ?? 0,
            widening: try saved.decodeIfPresent(Double.self, forKey: .widening) ?? 0,
            wideningSpeed: try saved.decodeIfPresent(Double.self, forKey: .wideningSpeed) ?? 0,
            isReversed: try saved.decodeIfPresent(Bool.self, forKey: .isReversed) ?? false,
            seed: try saved.decode(Int.self, forKey: .seed),
            segments: try saved.decodeIfPresent([RiverSegment].self, forKey: .segments) ?? []
        )
    }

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

    func widthVariation(ofSegment index: Int) -> Double { segment(index).widthVariation ?? widthVariation }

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
