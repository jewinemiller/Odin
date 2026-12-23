import CoreGraphics

/// Works out a map's land from its strokes, in the order they were drawn: the brush adds to the
/// land so far and the eraser takes away from it. The result is one outline around all of it.
enum Landmass {
    static func applying(_ stroke: LandStroke, to land: CGPath) -> CGPath {
        let outline = Coastline.outline(of: stroke)
        return stroke.isEraser ? land.subtracting(outline) : land.union(outline)
    }

    /// The land after each of the last `count` strokes, the finished map last. Empty with no strokes.
    static func stages(of strokes: [LandStroke], last count: Int) -> [CGPath] {
        var land: CGPath = CGMutablePath()
        var stages: [CGPath] = []
        for (index, stroke) in strokes.enumerated() {
            land = applying(stroke, to: land)
            if index >= strokes.count - count { stages.append(land) }
        }
        return stages
    }

    /// The land without one of its strokes, and what the strokes after it alone leave as land.
    /// Whatever the missing stroke becomes, taking it from the first and adding back the second
    /// gives the whole map, without working through every stroke again.
    static func surroundings(of index: Int, in strokes: [LandStroke]) -> (without: CGPath, later: CGPath) {
        var without: CGPath = CGMutablePath()
        var later: CGPath = CGMutablePath()
        for (other, stroke) in strokes.enumerated() where other != index {
            without = applying(stroke, to: without)
            if other > index { later = applying(stroke, to: later) }
        }
        return (without, later)
    }
}

/// The lines that follow a coast out to sea, as on old maps.
enum CoastRipples {
    /// How far each line usually is from the coast, in the page's points; they spread as they go out.
    static let distances: [CGFloat] = [3.5, 8, 13.5, 20, 27.5]

    /// How strongly to draw each line; they fade as they go out.
    static func opacity(ofLine index: Int) -> CGFloat { 0.75 - CGFloat(index) * 0.13 }

    /// The dashes and gaps that break a line up, or nil for an unbroken one. The dashes are of
    /// uneven lengths, so they look drawn by hand.
    static func dashes(gap: Double) -> [CGFloat]? {
        guard gap >= 1 else { return nil }
        return [18, gap, 9, gap * 1.3, 26, gap * 0.8, 13, gap * 1.1]
    }

    /// Where in the dashes each line starts, so the gaps of neighbouring lines don't match up.
    static func dashStart(ofLine index: Int) -> CGFloat { CGFloat(index) * 23 }

    /// The first `count` lines around some land, nearest first. Each also has a copy inside the
    /// land, so cover them with it. Slow for a detailed map: call off the main thread.
    static func lines(around land: CGPath, spread: Double, count: Int = distances.count) -> [CGPath] {
        distances.prefix(count).map { usual in
            let distance = usual * spread
            // Lines further out are smoother, so they need fewer points, which keeps this quick.
            return simplified(land, spacing: max(distance * 0.45, 2))
                .copy(strokingWithWidth: distance * 2, lineCap: .round, lineJoin: .round, miterLimit: 1)
                .normalized()
        }
    }

    /// A path of closed straight-lined shapes, keeping only points at least `spacing` apart.
    private static func simplified(_ path: CGPath, spacing: CGFloat) -> CGPath {
        let simple = CGMutablePath()
        var kept: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint:
                kept = [element.pointee.points[0]]
            case .addLineToPoint:
                let point = element.pointee.points[0]
                guard let last = kept.last, hypot(point.x - last.x, point.y - last.y) >= spacing else { return }
                kept.append(point)
            case .closeSubpath:
                guard kept.count > 2 else { return }
                simple.addLines(between: kept)
                simple.closeSubpath()
            default:
                break
            }
        }
        return simple
    }
}
