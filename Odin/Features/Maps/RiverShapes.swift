import CoreGraphics
import Foundation

/// Natural shapes to start from, each a little different. What they leave is drawn or set like
/// anything else, to be erased or changed.
enum RiverShapes {
    private static func random(_ range: ClosedRange<Double>) -> Double { .random(in: range) }

    /// A lake cut off from a river's bend: a crescent open towards the river.
    static func oxbow(at point: CGPoint, by river: RiverNetwork, brush: LandBrush) -> LandStroke? {
        guard let (channel, place) = river.nearest(to: point) else { return nil }
        let walk = CourseWalk(river.courses[channel])
        let frame = walk.frame(at: walk.index(atMark: place.mark))
        let tap = frame.local(point)
        let size = max(brush.width * 1.7, place.brush.width * 0.9, 4) * random(0.85...1.2)
        let side: Double = tap.y < 0 ? -1 : 1
        // Tapped on or by the river, it goes just clear of the bank.
        let clear = place.brush.width / 2 + size + brush.width / 2 + 2
        let centre = CGPoint(x: tap.x, y: side * max(abs(tap.y), clear))
        let (stretch, lean, reach) = (random(0.8...1.35), random(-0.35...0.35), random(1.9...2.35))

        var stroke = LandStroke(brush: brush, material: .lake)
        for step in 0...28 {
            let angle = (Double(step) / 14 - 1) * reach + lean
            let uneven = 1 + 0.08 * sin(angle * 3 + stretch * 9)
            stroke.add(frame.onPage(CGPoint(x: centre.x + sin(angle) * size * stretch * uneven, y: centre.y + side * cos(angle) * size * uneven)))
        }
        return stroke
    }

    /// Water at a river's source: a small round spring, or a lake.
    static func source(of river: RiverNetwork, isSpring: Bool) -> LandStroke? {
        guard let (place, upstream) = source(of: river) else { return nil }
        let width = isSpring ? max(place.brush.width * 1.6, 5) : max(place.brush.width * 2.6, 16)
        var stroke = LandStroke(brush: LandBrush(width: width, roughness: isSpring ? 0.25 : 0.55), material: .lake)
        guard !isSpring else {
            stroke.add(place.point)
            return stroke
        }
        let centre = CGPoint(x: place.point.x + upstream.dx * width * 0.6, y: place.point.y + upstream.dy * width * 0.6)
        let turn = random(0...(2 * .pi))
        stroke.add(place.point)
        for step in 0..<4 {
            let angle = turn + Double(step) * random(1.2...2)
            let distance = width * random(0.35...0.8)
            stroke.add(CGPoint(x: centre.x + cos(angle) * distance, y: centre.y + sin(angle) * distance))
        }
        return stroke
    }

    /// Thin streams that come together where a river starts, as branches of it.
    static func headwaters(of river: RiverNetwork) -> [RiverChannel] {
        guard let main = river.channels.first, let (place, upstream) = source(of: river) else { return [] }
        let first: Double = Bool.random() ? 1 : -1
        let page = CGRect(origin: .zero, size: CGSize(width: 800, height: 800)).insetBy(dx: 4, dy: 4)
        return [(0.02, 0.5), (0.16, -0.7), (0.34, 0.95)].compactMap { part, turn in
            let mark = main.style.isReversed ? Double(main.segmentCount) - part : part
            guard let start = RiverNetwork.place(at: mark, in: river.courses[0]) else { return nil }
            let angle = turn * first * random(0.8...1.2)
            let length = min(max(place.brush.width * 5, 32), 80) * random(0.8...1.3)
            let way = CGVector(dx: upstream.dx * cos(angle) - upstream.dy * sin(angle), dy: upstream.dy * cos(angle) + upstream.dx * sin(angle))
            let end = CGPoint(
                x: min(max(start.point.x + way.dx * length, page.minX), page.maxX),
                y: min(max(start.point.y + way.dy * length, page.minY), page.maxY)
            )
            return RiverChannel(
                points: [start.point, end],
                brush: LandBrush(width: max(main.brush.width * 0.4, RiverStyle.widths.lowerBound), roughness: main.brush.roughness),
                style: RiverStyle(meander: max(main.style.meander, 0.6), isReversed: true, seed: .random(in: 0..<1_000_000)),
                origin: .init(channel: 0, mark: mark)
            )
        }
    }

    /// Where the river itself starts, and the way back from there.
    private static func source(of river: RiverNetwork) -> (place: RiverPlace, upstream: CGVector)? {
        guard let main = river.channels.first, let course = river.courses.first, course.count > 1,
              let place = main.style.isReversed ? course.last : course.first else { return nil }
        let flow = river.flow(of: 0, at: place)
        return (place, CGVector(dx: -flow.dx, dy: -flow.dy))
    }
}
