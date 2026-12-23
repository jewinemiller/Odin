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
    /// The points set for a river under way, and the path through them.
    private let waypointPath = CAShapeLayer()
    private let waypointDots = CAShapeLayer()
    private let selectedDot = CAShapeLayer()
    /// Down the middle of the river's selected segment.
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
        addLine(waypointPath, width: 1, color: .odinEmber)
        addLine(segmentLine, width: 1, color: .odinGoldLeaf)
        segmentLine.lineCap = .round
        addFill(waypointDots, color: .odinEmber)
        waypointDots.strokeColor = UIColor(Color.odinVellum).cgColor
        addFill(selectedDot, color: .odinGoldLeaf)
        selectedDot.strokeColor = UIColor(Color.odinEmber).cgColor
        // Above any pen strokes, which are a view of their own.
        for mark in [waypointPath, segmentLine, waypointDots, selectedDot] { mark.zPosition = 1 }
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

    /// Marks the points set for a river, and the one selected, the same size on screen at any zoom.
    func showWaypoints(_ points: [CGPoint], selected: Int?, zoom: CGFloat) {
        let path = CGMutablePath()
        if points.count > 1 { path.addLines(between: points) }
        let dots = CGMutablePath()
        let selectedPath = CGMutablePath()

        func addDot(at point: CGPoint, radius: CGFloat, to path: CGMutablePath) {
            path.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }

        for (index, point) in points.enumerated() where index != selected { addDot(at: point, radius: 6 / zoom, to: dots) }
        if let selected, points.indices.contains(selected) { addDot(at: points[selected], radius: 8 / zoom, to: selectedPath) }
        withoutAnimation {
            waypointPath.path = path
            waypointPath.lineWidth = 1 / zoom
            waypointPath.lineDashPattern = [NSNumber(value: 4 / zoom), NSNumber(value: 4 / zoom)]
            waypointDots.path = dots
            waypointDots.lineWidth = 1.5 / zoom
            selectedDot.path = selectedPath
            selectedDot.lineWidth = 2.5 / zoom
        }
    }

    /// Marks the river's selected segment, or none when empty.
    func showSegment(_ points: [CGPoint], zoom: CGFloat) {
        let line = CGMutablePath()
        if points.count > 1 { line.addLines(between: points) }
        withoutAnimation {
            segmentLine.path = line
            segmentLine.lineWidth = 2 / zoom
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
