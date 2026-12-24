import CoreGraphics
import Foundation

/// Turns land strokes into landmasses with a natural coast: takes the smooth outline of the brush's
/// path and pushes every point of it about by noise.
///
/// The noise depends only on where a point is on the page, so a coast stays put while its stroke is
/// still being drawn, and comes out the same every time a map is opened. Changing the numbers here
/// redraws the coasts of every saved map.
enum Coastline {
    /// Points in each piece of a stroke. Outlining it piece by piece means only the last piece is
    /// worked out again as the stroke grows.
    private static let pieceLength = 64

    /// The outline of a whole stroke that isn't a river. Its pieces overlap, so fill it with the winding rule.
    static func outline(of stroke: LandStroke) -> CGPath {
        var drawing = LiveOutline()
        return drawing.outline(of: stroke)
    }

    /// The outline of a stroke as it grows, keeping the pieces already finished.
    struct LiveOutline {
        private var finished = CGMutablePath()
        private var finishedPieces = 0

        mutating func outline(of stroke: LandStroke) -> CGPath {
            // A piece is finished once the point after it, which its end curves towards, is known.
            while stroke.points.count > (finishedPieces + 1) * pieceLength {
                finished.addPath(piece(finishedPieces, of: stroke))
                finishedPieces += 1
            }
            let whole = CGMutablePath()
            whole.addPath(finished)
            whole.addPath(piece(finishedPieces, of: stroke))
            return whole
        }
    }

    // MARK: Outline

    private static func piece(_ index: Int, of stroke: LandStroke) -> CGPath {
        let start = index * pieceLength
        let spine = spine(through: stroke.points, from: start, to: min(start + pieceLength, stroke.points.count))
        let smooth = spine
            .copy(strokingWithWidth: stroke.brush.width, lineCap: .round, lineJoin: .round, miterLimit: 1)
            .normalized()
            .flattened(threshold: 0.2)
        return roughen(smooth, brush: stroke.brush)
    }

    /// The brush's path over some of a stroke's points, curving between their midpoints.
    private static func spine(through points: [CGPoint], from start: Int, to end: Int) -> CGPath {
        let path = CGMutablePath()
        guard start < end else { return path }
        path.move(to: start == 0 ? points[0] : middle(points[start - 1], points[start]))
        for index in start..<end where index + 1 < points.count {
            path.addQuadCurve(to: middle(points[index], points[index + 1]), control: points[index])
        }
        guard end == points.count, let last = points.last else { return path }
        // The nudge gives a single tap a length, without which it has no outline.
        path.addLine(to: CGPoint(x: last.x + 0.01, y: last.y))
        return path
    }

    private static func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    /// How far apart the points of a coast are.
    static func step(for brush: LandBrush) -> Double { min(max(brush.width * 0.03, 0.7), 1.8) }

    /// Where points of a river's banks end up once they're roughened, where its brush is `local`.
    static func roughened(_ points: [CGPoint], brush: LandBrush, widest: Double, local: LandBrush) -> [CGPoint] {
        let noise = CoastNoise(brush: brush, widest: widest)
        let strengths = noise.strengths(for: local)
        return points.map { noise.move($0, strengths: strengths) }
    }

    /// Splits a path of straight lines into short steps and moves each one by the noise. A river
    /// changes along its length: `local` gives its brush at each place, no wider than `widest`.
    static func roughen(_ path: CGPath, brush: LandBrush, widest: Double? = nil, local: ((CGPoint) -> LandBrush)? = nil) -> CGPath {
        guard local != nil || brush.roughness > 0 else { return path }
        let noise = CoastNoise(brush: brush, widest: widest ?? brush.width)
        let usual = noise.strengths(for: brush)
        let step = step(for: brush)
        let rough = CGMutablePath()
        var first = CGPoint.zero
        var last = CGPoint.zero

        func move(_ point: CGPoint) -> CGPoint { noise.move(point, strengths: local.map { noise.strengths(for: $0(point)) } ?? usual) }

        func addLine(to end: CGPoint) {
            let steps = max(Int((hypot(end.x - last.x, end.y - last.y) / step).rounded(.up)), 1)
            for index in 1...steps {
                let along = CGFloat(index) / CGFloat(steps)
                rough.addLine(to: move(CGPoint(x: last.x + (end.x - last.x) * along, y: last.y + (end.y - last.y) * along)))
            }
            last = end
        }

        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint:
                first = element.pointee.points[0]
                last = first
                rough.move(to: move(first))
            case .addLineToPoint:
                addLine(to: element.pointee.points[0])
            case .closeSubpath:
                addLine(to: first)
                rough.closeSubpath()
            default:
                break
            }
        }
        return rough
    }
}

/// Layers of noise from broad bays down to small rocks, scaled to the brush.
private struct CoastNoise {
    private struct Layer {
        let size: Double
        /// 0 for the broadest that suits the brush, counting up through finer ones. Broader ones,
        /// for places wider than the brush, are below 0.
        let level: Int
    }

    private let layers: [Layer]
    private let width: Double

    init(brush: LandBrush, widest: Double) {
        width = brush.width
        let broadest = -max(Int(log2(max(widest / brush.width, 1)).rounded(.up)), 0)
        var layers: [Layer] = []
        var size = brush.width * 0.9 * pow(2, Double(-broadest))
        while size > 1.6 {
            layers.append(Layer(size: size, level: broadest + layers.count))
            size /= 2
        }
        self.layers = layers
    }

    /// How far each layer moves a point where the brush is as given. The layers themselves stay the
    /// same wherever that is, so a coast doesn't break where its brush changes.
    func strengths(for brush: LandBrush) -> [Double] {
        // A rougher coast keeps more of its strength in the small layers, which make it jagged.
        let falloff = 0.45 + 0.1 * brush.roughness
        let first = -log2(max(brush.width / width, 1))
        let full = brush.width * 0.32 * brush.roughness
        return layers.map { layer in
            let level = Double(layer.level) - first
            // Layers too broad for this width fade out.
            return level < 0 ? full * max(1 + level, 0) : full * pow(falloff, level)
        }
    }

    func move(_ point: CGPoint, strengths: [Double]) -> CGPoint {
        zip(layers, strengths).reduce(into: point) { moved, pair in
            let (layer, strength) = pair
            guard strength > 0 else { return }
            let x = point.x / layer.size
            let y = point.y / layer.size
            moved.x += MapNoise.noise(x, y, seed: layer.level * 2) * strength
            moved.y += MapNoise.noise(x, y, seed: layer.level * 2 + 1) * strength
        }
    }
}

/// Random values that are always the same for the same place, so maps redraw exactly.
enum MapNoise {
    /// Smooth noise from -1 to 1: random values at whole numbers, blended between.
    static func noise(_ x: Double, _ y: Double, seed: Int) -> Double {
        let left = x.rounded(.down)
        let top = y.rounded(.down)
        let across = blend(x - left)
        let down = blend(y - top)
        let column = Int(left)
        let row = Int(top)
        let above = value(column, row, seed) * (1 - across) + value(column + 1, row, seed) * across
        let below = value(column, row + 1, seed) * (1 - across) + value(column + 1, row + 1, seed) * across
        return above * (1 - down) + below * down
    }

    private static func blend(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    /// A fixed random value from -1 to 1 for a whole-numbered place.
    static func value(_ column: Int, _ row: Int, _ seed: Int) -> Double {
        var hash = UInt64(bitPattern: Int64(column)) &* 0x9E37_79B9_7F4A_7C15
        hash ^= UInt64(bitPattern: Int64(row)) &* 0xC2B2_AE3D_27D4_EB4F
        hash ^= UInt64(bitPattern: Int64(seed + 1)) &* 0x1656_67B1_9E37_79F9
        hash = (hash ^ (hash >> 30)) &* 0xBF58_476D_1CE4_E5B9
        hash = (hash ^ (hash >> 27)) &* 0x94D0_49BB_1331_11EB
        hash ^= hash >> 31
        return Double(hash >> 11) / Double(1 << 52) - 1
    }
}
