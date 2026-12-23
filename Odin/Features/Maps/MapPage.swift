import PencilKit
import SwiftUI

/// The sheet every map is drawn on: sea, with land over it.
enum MapPage {
    /// Square, so it suits a folded and an unfolded phone alike. Land is stored in these points, so
    /// changing it would shift every saved map.
    static let size = CGSize(width: 800, height: 800)

    /// How wide the coast's line is drawn. Half of it is hidden under the land.
    static let coastWidth: CGFloat = 1.8

    /// Several strokes' outlines as one. To draw land, stroke this for the coast and then fill it
    /// over the top, which hides every line inside the land and leaves one coast around it all.
    static func land(_ outlines: [CGPath]) -> CGPath {
        let land = CGMutablePath()
        outlines.forEach { land.addPath($0) }
        return land
    }

    /// A map as a small picture, with a heavier coast that shows at that size.
    static func picture(land strokes: [LandStroke], ink: Data?) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let page = CGRect(origin: .zero, size: size)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            UIColor(Color.odinOcean).setFill()
            renderer.fill(page)
            let context = renderer.cgContext
            let land = land(strokes.map(Coastline.outline))
            context.setLineJoin(.round)
            context.setLineWidth(coastWidth * 2.5)
            context.setStrokeColor(UIColor(Color.odinInk).cgColor)
            context.addPath(land)
            context.strokePath()
            context.setFillColor(UIColor(Color.odinLand).cgColor)
            context.addPath(land)
            context.fillPath()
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
    // Both coasts lie beneath both lands, so the stroke under way joins the land it touches.
    private let coast = CAShapeLayer()
    private let strokeCoast = CAShapeLayer()
    private let land = CAShapeLayer()
    private let strokeLand = CAShapeLayer()

    init(ink: Data?) {
        super.init(frame: CGRect(origin: .zero, size: MapPage.size))
        isUserInteractionEnabled = false
        clipsToBounds = true
        backgroundColor = UIColor(Color.odinOcean)
        layer.borderColor = UIColor(Color.odinInk).cgColor
        layer.borderWidth = 1
        for line in [coast, strokeCoast] {
            line.fillColor = nil
            line.strokeColor = UIColor(Color.odinInk).cgColor
            line.lineWidth = MapPage.coastWidth
            line.lineJoin = .round
            layer.addSublayer(line)
        }
        for fill in [land, strokeLand] {
            fill.fillColor = UIColor(Color.odinLand).cgColor
            layer.addSublayer(fill)
        }
        guard let picture = MapPage.inkPicture(ink, scale: 3) else { return }
        let inkView = UIImageView(image: picture)
        inkView.frame = bounds
        addSubview(inkView)
    }

    required init?(coder: NSCoder) {
        fatalError("MapPageView is made in code")
    }

    /// Shows the finished land, in place of any stroke under way.
    func showLand(_ path: CGPath) {
        withoutAnimation {
            coast.path = path
            land.path = path
            strokeCoast.path = nil
            strokeLand.path = nil
        }
    }

    /// Shows the stroke under way; nil to take it away.
    func showStroke(_ path: CGPath?) {
        withoutAnimation {
            strokeCoast.path = path
            strokeLand.path = path
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
