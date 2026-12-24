import PencilKit
import SwiftUI

/// The sheet every map is drawn on: sea, with land over it.
enum MapPage {
    /// Square, so it suits a folded and an unfolded phone alike. Land is stored in these points, so
    /// changing it would shift every saved map.
    static let size = CGSize(width: 800, height: 800)

    /// How wide the coast's line is drawn. Half of it is hidden under the land.
    static let coastWidth: CGFloat = 1.8

    static let rippleWidth: CGFloat = 1

    /// A map as a small picture, with heavier lines that show at that size.
    static func picture(land strokes: [LandStroke], ripples: RippleStyle, ink: Data?) -> UIImage {
        let heavier: CGFloat = 2.5
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let page = CGRect(origin: .zero, size: size)
        let land = Landmass.stages(of: strokes, last: 1).last ?? CGMutablePath()
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext

            func fill(_ path: CGPath, with color: Color) {
                context.setFillColor(UIColor(color).cgColor)
                context.addPath(path)
                context.fillPath()
            }

            func line(_ path: CGPath, width: CGFloat, color: Color) {
                context.setLineWidth(width * heavier)
                context.setStrokeColor(UIColor(color).cgColor)
                context.addPath(path)
                context.strokePath()
            }

            context.setLineJoin(.round)
            fill(CGPath(rect: page, transform: nil), with: .odinOcean)
            let dashes = CoastRipples.dashes(gap: ripples.gap) ?? []
            for (index, ripple) in CoastRipples.lines(around: land, spread: ripples.spread, count: ripples.count).enumerated() {
                context.setLineDash(phase: CoastRipples.dashStart(ofLine: index), lengths: dashes)
                line(ripple, width: rippleWidth, color: .odinRipple.opacity(CoastRipples.opacity(ofLine: index)))
            }
            context.setLineDash(phase: 0, lengths: [])
            line(land, width: coastWidth, color: .odinInk)
            fill(land, with: .odinLand)
            inkPicture(ink, scale: 1)?.draw(in: page)
        }
    }

    /// The pen strokes on maps made before the land brush; nil when there are none.
    static func inkPicture(_ data: Data?, scale: CGFloat) -> UIImage? {
        guard let data, let drawing = try? PKDrawing(data: data) else { return nil }
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: CGRect(origin: .zero, size: size), scale: scale)
        }
        return image
    }
}

/// Shows the page while it's being drawn on. The stroke under way has layers of its own, so the
/// rest of the land isn't drawn again as it grows.
final class MapPageView: UIView {
    private let ripples = CoastRipples.distances.map { _ in CAShapeLayer() }
    /// Sea over the ripples' copies inside the land, which erasing would otherwise uncover.
    private let rippleCover = CAShapeLayer()
    // Both coasts lie beneath both lands, so the stroke under way joins the land it touches.
    private let coast = CAShapeLayer()
    private let strokeCoast = CAShapeLayer()
    private let land = CAShapeLayer()
    private let strokeLand = CAShapeLayer()
    // A river under way: the channel being changed, and the rest of it fainter beneath.
    private let otherCourses = CAShapeLayer()
    private let otherTethers = CAShapeLayer()
    private let otherDots = CAShapeLayer()
    private let courseLine = CAShapeLayer()
    /// From each point to where the river passes it, ending in a small dot there.
    private let tethers = CAShapeLayer()
    private let courseDots = CAShapeLayer()
    private let selectedDot = CAShapeLayer()
    /// Down the middle of the river's selected segment, or round its selected island.
    private let segmentLine = CAShapeLayer()

    /// Shows as many ripple lines as the style has, broken up by its gaps. Lines at another spread
    /// have to be worked out and given to `showRipples`.
    func styleRipples(_ style: RippleStyle) {
        let dashes = CoastRipples.dashes(gap: style.gap)?.map { NSNumber(value: $0) }
        withoutAnimation {
            for (index, ripple) in ripples.enumerated() {
                ripple.isHidden = index >= style.count
                ripple.lineDashPattern = dashes
            }
        }
    }

    init(ink: Data?) {
        super.init(frame: CGRect(origin: .zero, size: MapPage.size))
        isUserInteractionEnabled = false
        clipsToBounds = true
        backgroundColor = UIColor(Color.odinOcean)
        layer.borderColor = UIColor(Color.odinInk).cgColor
        layer.borderWidth = 1
        for (index, ripple) in ripples.enumerated() {
            ripple.isHidden = true
            ripple.lineDashPhase = CoastRipples.dashStart(ofLine: index)
            addLine(ripple, width: MapPage.rippleWidth, color: .odinRipple.opacity(CoastRipples.opacity(ofLine: index)))
        }
        addFill(rippleCover, color: .odinOcean)
        addLine(coast, width: MapPage.coastWidth, color: .odinInk)
        addLine(strokeCoast, width: MapPage.coastWidth, color: .odinInk)
        addFill(land, color: .odinLand)
        addFill(strokeLand, color: .odinLand)
        addLine(otherCourses, width: 1, color: .odinEmber.opacity(0.6))
        addTethers(otherTethers, opacity: 0.6)
        addFill(otherDots, color: .odinVellum)
        otherDots.strokeColor = UIColor(Color.odinEmber).cgColor
        addLine(courseLine, width: 1, color: .odinEmber)
        addLine(segmentLine, width: 1, color: .odinGoldLeaf)
        segmentLine.lineCap = .round
        addTethers(tethers, opacity: 0.9)
        addFill(courseDots, color: .odinEmber)
        courseDots.strokeColor = UIColor(Color.odinVellum).cgColor
        addFill(selectedDot, color: .odinGoldLeaf)
        selectedDot.strokeColor = UIColor(Color.odinEmber).cgColor
        // Above any pen strokes, which are a view of their own.
        for mark in [otherCourses, otherTethers, otherDots, courseLine, segmentLine, tethers, courseDots, selectedDot] { mark.zPosition = 1 }
        guard let picture = MapPage.inkPicture(ink, scale: 3) else { return }
        let inkView = UIImageView(image: picture)
        inkView.frame = bounds
        addSubview(inkView)
    }

    required init?(coder: NSCoder) {
        fatalError("MapPageView is made in code")
    }

    private func addLine(_ line: CAShapeLayer, width: CGFloat, color: Color) {
        line.fillColor = nil
        line.strokeColor = UIColor(color).cgColor
        line.lineWidth = width
        line.lineJoin = .round
        layer.addSublayer(line)
    }

    private func addFill(_ fill: CAShapeLayer, color: Color) {
        fill.fillColor = UIColor(color).cgColor
        layer.addSublayer(fill)
    }

    private func addTethers(_ tethers: CAShapeLayer, opacity: Float) {
        addFill(tethers, color: .odinEmber)
        tethers.strokeColor = UIColor(Color.odinEmber).cgColor
        tethers.opacity = opacity
    }

    /// Shows the land, in place of any stroke under way.
    func showLand(_ path: CGPath) {
        withoutAnimation {
            coast.path = path
            land.path = path
            strokeCoast.path = nil
            strokeLand.path = nil
        }
    }

    /// Shows ripple lines worked out for some land.
    func showRipples(_ lines: [CGPath], around land: CGPath) {
        withoutAnimation {
            for (ripple, line) in zip(ripples, lines) { ripple.path = line }
            rippleCover.path = land
        }
    }

    /// Shows a stroke of new land under way.
    func showStroke(_ path: CGPath) {
        withoutAnimation {
            strokeCoast.path = path
            strokeLand.path = path
        }
    }

    /// Marks where a river under way and all of its branches run, and the points set for them, the
    /// same size on screen at any zoom. Each point is tied to where the river passes it. The channel
    /// being changed stands out, with its selected segment, point or island, which has handles. Clears the marks when there's
    /// no river.
    func showRiver(_ river: ShownRiver?, zoom: CGFloat) {
        let others = CGMutablePath()
        let othersTies = CGMutablePath()
        let othersDots = CGMutablePath()
        let course = CGMutablePath()
        let ties = CGMutablePath()
        let dots = CGMutablePath()
        let selected = CGMutablePath()
        let segment = CGMutablePath()

        func addLine(through places: some Collection<RiverPlace>, to path: CGMutablePath) {
            if places.count > 1 { path.addLines(between: places.map(\.point)) }
        }
        func addDot(at point: CGPoint, radius: CGFloat, to path: CGMutablePath) {
            path.addEllipse(in: CGRect(x: point.x - radius / zoom, y: point.y - radius / zoom, width: radius * 2 / zoom, height: radius * 2 / zoom))
        }
        func addTies(of channel: Int, in network: RiverNetwork, to path: CGMutablePath) {
            for (point, anchor) in zip(network.channels[channel].points, network.anchors(of: channel)) {
                path.addLines(between: [point, anchor])
                addDot(at: anchor, radius: 2, to: path)
            }
        }

        if let river {
            for (index, channel) in river.network.channels.enumerated() where index != river.channel {
                addLine(through: river.network.courses[index], to: others)
                addTies(of: index, in: river.network, to: othersTies)
                for point in channel.points { addDot(at: point, radius: 4.5, to: othersDots) }
            }
            addLine(through: river.course, to: course)
            if !river.points.isEmpty { addTies(of: river.channel, in: river.network, to: ties) }
            addLine(through: river.course.filter { $0.segment == river.segment }, to: segment)
            for (index, point) in river.points.enumerated() {
                let isSelected = index == river.point
                addDot(at: point, radius: isSelected ? 8 : 6, to: isSelected ? selected : dots)
            }
            if let island = river.selectedIsland {
                segment.addLines(between: island.outline)
                segment.closeSubpath()
                let handle = island.sizeHandle(zoom: zoom)
                segment.addLines(between: [island.tip, handle])
                selected.addRect(CGRect(x: handle.x - 6 / zoom, y: handle.y - 6 / zoom, width: 12 / zoom, height: 12 / zoom))
                if island.canReshape(zoom: zoom) {
                    for point in island.edge { addDot(at: point, radius: 4.5, to: selected) }
                }
            }
        }
        withoutAnimation {
            for (line, path) in [(otherCourses, others), (courseLine, course)] {
                line.path = path
                line.lineWidth = 1.5 / zoom
                line.lineDashPattern = [NSNumber(value: 4 / zoom), NSNumber(value: 4 / zoom)]
            }
            segmentLine.path = segment
            segmentLine.lineWidth = (river?.island == nil ? 3 : 1.5) / zoom
            selectedDot.path = selected
            selectedDot.lineWidth = (river?.island == nil ? 2.5 : 1.5) / zoom
            for (marks, path, width) in [(otherTethers, othersTies, 1), (tethers, ties, 1), (otherDots, othersDots, 1.5), (courseDots, dots, 1.5)] {
                marks.path = path
                marks.lineWidth = width / zoom
            }
        }
    }

    /// Shows the line being drawn round a new island.
    func showIslandLine(_ line: [CGPoint], zoom: CGFloat) {
        let path = CGMutablePath()
        path.addLines(between: line)
        withoutAnimation {
            segmentLine.path = path
            segmentLine.lineWidth = 2.5 / zoom
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
