import SwiftUI

/// A hand-drawn style map of Eldmere, authored in a 1000 × 800 world space.
/// `focus` and `zoom` crop into it, so the same map serves the editor and location banners.
struct MapArtwork: View {
    var focus: CGPoint? = nil
    var zoom: CGFloat = 1
    var selected: String? = nil

    static let worldSize = CGSize(width: 1000, height: 800)

    var body: some View {
        Canvas { ctx, size in
            let world = Self.worldSize
            let scale = max(size.width / world.width, size.height / world.height) * zoom
            let center = focus ?? CGPoint(x: world.width / 2, y: world.height / 2)
            ctx.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -center.x, y: -center.y)
            MapPainter.draw(in: &ctx, selected: selected)
        }
        .background(Color.odinVellum)
        .accessibilityLabel("Map of Eldmere")
    }
}

// MARK: - Map content

enum MapFeatures {
    struct Settlement {
        let name: String
        let point: CGPoint
        var isCapital = false
    }

    static let coast: [CGPoint] = [
        CGPoint(x: -200, y: -200), CGPoint(x: 720, y: -200), CGPoint(x: 700, y: 60), CGPoint(x: 760, y: 140),
        CGPoint(x: 730, y: 230), CGPoint(x: 800, y: 300), CGPoint(x: 780, y: 380), CGPoint(x: 712, y: 418),
        CGPoint(x: 690, y: 500), CGPoint(x: 610, y: 560), CGPoint(x: 560, y: 640), CGPoint(x: 470, y: 620),
        CGPoint(x: 420, y: 700), CGPoint(x: 330, y: 690), CGPoint(x: 260, y: 740), CGPoint(x: 160, y: 700),
        CGPoint(x: -200, y: 1000),
    ]

    static let islands: [[CGPoint]] = [
        [CGPoint(x: 840, y: 560), CGPoint(x: 890, y: 535), CGPoint(x: 935, y: 580), CGPoint(x: 905, y: 635), CGPoint(x: 850, y: 622)],
        [CGPoint(x: 615, y: 722), CGPoint(x: 660, y: 702), CGPoint(x: 684, y: 742), CGPoint(x: 642, y: 764)],
    ]

    static let mountains: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [
        (430, 195, 34), (470, 172, 42), (508, 202, 36), (545, 182, 46), (582, 212, 36),
        (615, 240, 30), (455, 232, 26), (524, 244, 28), (565, 258, 24),
    ]

    static let settlements = [
        Settlement(name: "Haldor's Reach", point: CGPoint(x: 700, y: 428), isCapital: true),
        Settlement(name: "Thornhollow", point: CGPoint(x: 248, y: 388)),
        Settlement(name: "Greywater", point: CGPoint(x: 392, y: 530)),
        Settlement(name: "Ystrad", point: CGPoint(x: 300, y: 140)),
        Settlement(name: "Emberwatch", point: CGPoint(x: 560, y: 470)),
    ]

    static func point(of name: String) -> CGPoint {
        settlements.first { $0.name == name }?.point ?? .zero
    }

    /// Tree positions for a wood laid out as staggered rows.
    static func forest(origin: CGPoint, columns: Int, rows: Int) -> [CGPoint] {
        (0..<(columns * rows)).map { i in
            let row = i / columns
            let col = i % columns
            let stagger: CGFloat = row.isMultiple(of: 2) ? 0 : 11
            let jitter = sin(CGFloat(i) * 1.7) * 4
            return CGPoint(x: origin.x + CGFloat(col) * 22 + stagger + jitter, y: origin.y + CGFloat(row) * 19)
        }
    }
}

// MARK: - Painter

enum MapPainter {
    static func draw(in ctx: inout GraphicsContext, selected: String?) {
        drawSea(&ctx)
        drawLand(&ctx)
        drawForests(&ctx)
        drawRivers(&ctx)
        drawRoads(&ctx)
        drawMountains(&ctx)
        drawRegionLabels(&ctx)
        drawSettlements(&ctx, selected: selected)
    }

    private static let ink = Color.odinInk

    private static func smoothPath(_ points: [CGPoint]) -> Path {
        Path { path in
            let n = points.count
            func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            path.move(to: mid(points[n - 1], points[0]))
            for i in 0..<n {
                path.addQuadCurve(to: mid(points[i], points[(i + 1) % n]), control: points[i])
            }
            path.closeSubpath()
        }
    }

    private static func drawSea(_ ctx: inout GraphicsContext) {
        ctx.fill(Path(CGRect(x: -1000, y: -1000, width: 3000, height: 2800)), with: .color(Color.odinTide.opacity(0.13)))
        let waves: [CGPoint] = [
            CGPoint(x: 850, y: 200), CGPoint(x: 905, y: 330), CGPoint(x: 820, y: 455), CGPoint(x: 945, y: 455),
            CGPoint(x: 760, y: 610), CGPoint(x: 540, y: 735), CGPoint(x: 880, y: 705), CGPoint(x: 940, y: 150),
            CGPoint(x: 360, y: 770),
        ]
        for wave in waves {
            var path = Path()
            path.move(to: wave)
            path.addQuadCurve(to: CGPoint(x: wave.x + 14, y: wave.y), control: CGPoint(x: wave.x + 7, y: wave.y - 7))
            path.addQuadCurve(to: CGPoint(x: wave.x + 28, y: wave.y), control: CGPoint(x: wave.x + 21, y: wave.y - 7))
            ctx.stroke(path, with: .color(Color.odinTide.opacity(0.55)), lineWidth: 1.4)
        }
    }

    private static func drawLand(_ ctx: inout GraphicsContext) {
        let shapes = [MapFeatures.coast] + MapFeatures.islands
        for shape in shapes {
            let path = smoothPath(shape)
            ctx.stroke(path, with: .color(Color.odinTide.opacity(0.12)), lineWidth: 30)
            ctx.stroke(path, with: .color(Color.odinTide.opacity(0.2)), lineWidth: 14)
            ctx.fill(path, with: .color(Color.odinVellum))
            ctx.stroke(path, with: .color(ink), lineWidth: 2.2)
        }
    }

    private static func drawForests(_ ctx: inout GraphicsContext) {
        let woods = MapFeatures.forest(origin: CGPoint(x: 168, y: 282), columns: 7, rows: 4)
            + MapFeatures.forest(origin: CGPoint(x: 430, y: 590), columns: 4, rows: 2)
        for tree in woods {
            var trunk = Path()
            trunk.move(to: CGPoint(x: tree.x, y: tree.y + 4))
            trunk.addLine(to: CGPoint(x: tree.x, y: tree.y + 12))
            ctx.stroke(trunk, with: .color(ink.opacity(0.7)), lineWidth: 1.2)
            let crown = Path(ellipseIn: CGRect(x: tree.x - 7, y: tree.y - 8, width: 14, height: 14))
            ctx.fill(crown, with: .color(Color.odinForest.opacity(0.5)))
            ctx.stroke(crown, with: .color(Color.odinForest), lineWidth: 1)
        }
    }

    private static func drawRivers(_ ctx: inout GraphicsContext) {
        var lethe = Path()
        lethe.move(to: CGPoint(x: 540, y: 262))
        lethe.addQuadCurve(to: CGPoint(x: 612, y: 340), control: CGPoint(x: 560, y: 330))
        lethe.addQuadCurve(to: CGPoint(x: 706, y: 420), control: CGPoint(x: 660, y: 345))
        var branch = Path()
        branch.move(to: CGPoint(x: 440, y: 268))
        branch.addQuadCurve(to: CGPoint(x: 612, y: 340), control: CGPoint(x: 500, y: 345))
        for river in [lethe, branch] {
            ctx.stroke(river, with: .color(Color.odinTide), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }

    private static func drawRoads(_ ctx: inout GraphicsContext) {
        let p = MapFeatures.point(of:)
        let legs: [(CGPoint, CGPoint, CGPoint)] = [
            (p("Thornhollow"), p("Greywater"), CGPoint(x: 300, y: 480)),
            (p("Greywater"), p("Emberwatch"), CGPoint(x: 470, y: 520)),
            (p("Emberwatch"), p("Haldor's Reach"), CGPoint(x: 640, y: 470)),
            (p("Thornhollow"), p("Ystrad"), CGPoint(x: 300, y: 250)),
        ]
        for (from, to, control) in legs {
            var road = Path()
            road.move(to: from)
            road.addQuadCurve(to: to, control: control)
            ctx.stroke(road, with: .color(Color.odinInkFaded.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
    }

    private static func drawMountains(_ ctx: inout GraphicsContext) {
        for m in MapFeatures.mountains {
            let peak = CGPoint(x: m.x, y: m.y - m.size * 0.8)
            let left = CGPoint(x: m.x - m.size * 0.6, y: m.y)
            let right = CGPoint(x: m.x + m.size * 0.6, y: m.y)
            var outline = Path()
            outline.move(to: left)
            outline.addLine(to: peak)
            outline.addLine(to: right)
            ctx.fill(Path { $0.addLines([left, peak, right]); $0.closeSubpath() }, with: .color(Color.odinVellum))
            var shade = Path()
            shade.addLines([peak, right, CGPoint(x: m.x + m.size * 0.1, y: m.y)])
            shade.closeSubpath()
            ctx.fill(shade, with: .color(ink.opacity(0.14)))
            ctx.stroke(outline, with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }
    }

    private static func drawRegionLabels(_ ctx: inout GraphicsContext) {
        let labels: [(String, CGPoint, CGFloat, Color)] = [
            ("THE EMBER MARCH", CGPoint(x: 560, y: 380), 20, ink.opacity(0.55)),
            ("THE ASHFELL", CGPoint(x: 520, y: 118), 15, ink.opacity(0.55)),
            ("THE VALE", CGPoint(x: 160, y: 560), 22, ink.opacity(0.55)),
            ("THORNHOLLOW WOOD", CGPoint(x: 232, y: 262), 12, Color.odinForest.opacity(0.8)),
            ("THE PALE SEA", CGPoint(x: 878, y: 255), 16, Color.odinTide),
        ]
        for (text, point, size, color) in labels {
            let label = Text(text)
                .font(.system(size: size, weight: .medium, design: .serif))
                .tracking(size * 0.35)
                .foregroundStyle(color)
            ctx.draw(label, at: point)
        }
    }

    private static func drawSettlements(_ ctx: inout GraphicsContext, selected: String?) {
        for town in MapFeatures.settlements {
            let p = town.point
            if town.isCapital {
                let outer = Path(ellipseIn: CGRect(x: p.x - 11, y: p.y - 11, width: 22, height: 22))
                ctx.fill(outer, with: .color(Color.odinGoldLeaf))
                ctx.stroke(outer, with: .color(ink), lineWidth: 2)
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(ink), lineWidth: 1.4)
            } else {
                let ring = Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14))
                ctx.fill(ring, with: .color(Color.odinVellum))
                ctx.stroke(ring, with: .color(ink), lineWidth: 1.8)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(ink))
            }
            if town.name == selected {
                let halo = Path(ellipseIn: CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44))
                ctx.stroke(halo, with: .color(Color.odinForest), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
            let label = Text(town.name)
                .font(.system(size: town.isCapital ? 19 : 16, weight: town.isCapital ? .semibold : .regular, design: .serif).italic())
                .foregroundStyle(ink)
            if town.isCapital {
                ctx.draw(label, at: CGPoint(x: p.x - 28, y: p.y), anchor: .trailing)
            } else {
                ctx.draw(label, at: CGPoint(x: p.x, y: p.y + 20), anchor: .top)
            }
        }
    }
}

// MARK: - Map furniture

/// Eight-pointed compass rose.
struct CompassRose: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.odinGold.opacity(0.7), lineWidth: 0.75).padding(size * 0.12)
            CompassStar()
                .fill(Color.odinGoldLeaf)
                .overlay(CompassStar().stroke(Color.odinInk, lineWidth: 1))
            Text("N")
                .font(.system(size: size * 0.18, weight: .semibold, design: .serif))
                .foregroundStyle(Color.odinInk)
                .offset(y: -size * 0.62)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct CompassStar: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        return Path { p in
            for i in 0..<16 {
                let angle = CGFloat(i) * .pi / 8 - .pi / 2
                let radius = i.isMultiple(of: 4) ? r : (i.isMultiple(of: 2) ? r * 0.5 : r * 0.16)
                let pt = CGPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
    }
}

/// Distance scale in leagues.
struct MapScaleBar: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 0) {
                ForEach(0..<4) { i in
                    Rectangle()
                        .fill(i.isMultiple(of: 2) ? Color.odinInk : Color.odinVellum)
                        .frame(width: 22, height: 5)
                }
            }
            .overlay(Rectangle().strokeBorder(Color.odinInk, lineWidth: 0.75))
            Text("40 leagues")
                .font(.system(size: 10, design: .serif).italic())
                .foregroundStyle(Color.odinInk)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// Double gold rule around a map, like a printed plate.
    func mapPlateFrame() -> some View {
        self
            .clipShape(.rect(cornerRadius: OdinMetrics.cornerRadius))
            .overlay(
                ZStack {
                    RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                        .strokeBorder(Color.odinGold.opacity(0.8), lineWidth: 1.25)
                    RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius - 2)
                        .strokeBorder(Color.odinGold.opacity(0.4), lineWidth: 0.5)
                        .padding(4)
                }
            )
    }
}
