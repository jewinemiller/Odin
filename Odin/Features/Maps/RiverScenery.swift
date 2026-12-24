import CoreGraphics
import Foundation

/// Draws the marks on a river's water, and the reeds of its marshes. All of it is laid out by where
/// it is, so it holds still while the river is worked on.
enum RiverScenery {
    /// `land` is what the river was cut through; its current is lost beyond that, in the sea.
    static func add(_ river: RiverNetwork, to ground: inout MapGround, through land: CGPath) {
        for (channel, course) in zip(river.channels, river.courses) where course.count > 1 {
            if river.channels[0].style.hasFlowLines { ground.add(current(along: course, seed: channel.style.seed).lineIntersection(land), to: .current) }
            if !river.paint.rapids.isEmpty {
                ground.add(rapids(along: course, isReversed: channel.style.isReversed, in: river.paint.rapids), to: .foam)
            }
            for mark in channel.falls ?? [] {
                let falls = falls(at: mark, along: course, isReversed: channel.style.isReversed)
                ground.add(falls.edge, to: .falls)
                ground.add(falls.foam, to: .foam)
            }
        }
    }

    /// Broken lines side by side down the river, more of them where it's wider.
    private static func current(along course: [RiverPlace], seed: Int) -> CGPath {
        let path = CGMutablePath()
        let walk = CourseWalk(course)
        let widest = course.map(\.brush.width).max() ?? 0
        let lanes = min(max(Int(widest / 5), 1), 7)
        for lane in 0..<lanes {
            let side = lanes == 1 ? 0 : Double(lane) / Double(lanes - 1) - 0.5
            var line: [CGPoint] = []
            func finish() {
                if line.count > 2 { path.addLines(between: line) }
                line = []
            }
            for index in stride(from: 0, to: course.count, by: 3) {
                let along = Double(index)
                // Outer lines run only where there's room for them.
                let width = course[index].brush.width
                let hasRoom = width > abs(side) * Double(lanes) * 4
                guard hasRoom, MapNoise.noise(along / 24, Double(lane) * 7.3, seed: seed + 5) > 0 else {
                    finish()
                    continue
                }
                let sway = MapNoise.noise(along / 40, Double(lane) * 3.1, seed: seed + 6) * 0.06
                line.append(walk.frame(at: index).onPage(CGPoint(x: 0, y: (side * 0.68 + sway) * width)))
            }
            finish()
        }
        return path
    }

    /// Short curved ripples across the flow, wherever rapids are drawn.
    private static func rapids(along course: [RiverPlace], isReversed: Bool, in area: CGPath) -> CGPath {
        let path = CGMutablePath()
        let walk = CourseWalk(course)
        let box = area.boundingBoxOfPath
        let spacing = max(course[0].point.distance(to: course[1].point), 0.1)
        let downstream = isReversed ? -1.0 : 1.0
        for (row, index) in stride(from: 0, to: course.count, by: max(Int(3 / spacing), 1)).enumerated() {
            let reach = course[index].brush.width / 2
            guard box.insetBy(dx: -reach, dy: -reach).contains(course[index].point) else { continue }
            let frame = walk.frame(at: index)
            let lanes = max(Int(reach / 2.4), 0)
            for lane in -lanes...lanes {
                let x = MapNoise.value(row, lane, 71) * 1.1
                let y = (Double(lane) + (row.isMultiple(of: 2) ? 0.25 : -0.25)) * 2.4 + MapNoise.value(row, lane, 72) * 0.5
                let half = 0.8 + 0.35 * MapNoise.value(row, lane, 73)
                guard abs(y) + half < reach, area.contains(frame.onPage(CGPoint(x: x, y: y))) else { continue }
                path.move(to: frame.onPage(CGPoint(x: x, y: y - half)))
                path.addQuadCurve(to: frame.onPage(CGPoint(x: x, y: y + half)), control: frame.onPage(CGPoint(x: x + 1.5 * downstream, y: y)))
            }
        }
        return path
    }

    /// The edge across the river, and water falling from it side by side.
    private static func falls(at mark: Double, along course: [RiverPlace], isReversed: Bool) -> (edge: CGPath, foam: CGPath) {
        let walk = CourseWalk(course)
        let index = walk.index(atMark: mark)
        let frame = walk.frame(at: index)
        let half = course[index].brush.width / 2
        let downstream = isReversed ? -1.0 : 1.0
        let drop = min(max(half * 0.7, 2.2), 7)
        /// Bowed a little upstream in the middle.
        func x(_ y: Double) -> Double { downstream * -0.25 * half * (1 - pow(y / half, 2)) }

        let edge = CGMutablePath()
        edge.addLines(between: (-8...8).map { step in
            let y = Double(step) / 8 * half
            return frame.onPage(CGPoint(x: x(y), y: y))
        })
        let foam = CGMutablePath()
        let count = max(Int(half * 2 / 1.1), 3)
        for step in 1..<count {
            let y = (Double(step) / Double(count) * 2 - 1) * half
            let length = drop * (0.8 + 0.3 * MapNoise.value(step, index, 81))
            foam.move(to: frame.onPage(CGPoint(x: x(y) + 0.5 * downstream, y: y)))
            foam.addLine(to: frame.onPage(CGPoint(x: x(y) + length * downstream, y: y)))
        }
        return (edge, foam)
    }

    /// Tufts scattered over a marsh.
    static func reeds(in marsh: CGPath) -> CGPath {
        let path = CGMutablePath()
        guard !marsh.isEmpty else { return path }
        let box = marsh.boundingBoxOfPath
        let spacing = 6.5
        for row in Int(box.minY / spacing)...Int(box.maxY / spacing) + 1 {
            for column in Int(box.minX / spacing)...Int(box.maxX / spacing) + 1 {
                let foot = CGPoint(
                    x: (Double(column) + (row.isMultiple(of: 2) ? 0.5 : 0) + 0.3 * MapNoise.value(column, row, 91)) * spacing,
                    y: (Double(row) + 0.3 * MapNoise.value(column, row, 92)) * spacing
                )
                guard marsh.contains(foot) else { continue }
                let size = 2.6 + 0.7 * MapNoise.value(column, row, 93)
                for lean in [-0.55, 0, 0.55] {
                    path.move(to: foot)
                    path.addLine(to: CGPoint(x: foot.x + lean * size, y: foot.y - size * (1 - 0.35 * abs(lean))))
                }
                path.move(to: CGPoint(x: foot.x - size * 0.75, y: foot.y + 0.4))
                path.addLine(to: CGPoint(x: foot.x + size * 0.75, y: foot.y + 0.4))
            }
        }
        return path
    }
}
