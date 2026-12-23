import SwiftUI

/// What dragging one finger, or the pencil, over a map does. Two fingers pan and zoom in both.
enum MapMode: String, CaseIterable {
    case pan = "Pan"
    case draw = "Draw"

    var systemImage: String {
        switch self {
        case .pan: "hand.raised"
        case .draw: "pencil"
        }
    }
}

/// What drawing puts on a map.
enum MapTool: String, CaseIterable {
    case land = "Landmass Brush"
    case eraser = "Eraser"
}

/// Something done to a map that can be undone and redone.
private enum MapChange {
    case stroke(LandStroke)
    case ripples(from: RippleStyle, to: RippleStyle)
}

/// Holds a map's land while it's being edited: adds strokes, undoes them, sets its
/// ripples, and saves once drawing pauses. Make one when a map is opened, not in a view's `init`, as it reads the whole map.
@MainActor
@Observable
final class MapCanvasController: Identifiable {
    /// The map's land; nil when it can't be read, and then it is left untouched.
    private(set) var strokes: [LandStroke]?
    /// Every change that can be undone, oldest first: the strokes the map opened with, then all that's
    /// been done since.
    private var done: [MapChange]
    private var undone: [MapChange] = []
    /// When the ripples last changed, to tell one drag of a slider from the next.
    @ObservationIgnored private var ripplesChanged = Date.distantPast

    @ObservationIgnored let map: WorldMap
    @ObservationIgnored private weak var canvas: MapCanvasView?
    /// The land after each of the latest strokes, so undoing one doesn't work out the map again.
    @ObservationIgnored private var stages: [CGPath] = []
    private nonisolated static let stagesKept = 30
    /// False while the land is being worked out from all of its strokes; nothing can change then.
    private var isReady = false
    /// Whether the latest ripple lines worked out, or being worked out, suit the land and style as they are.
    @ObservationIgnored private var ripplesAreCurrent = false
    @ObservationIgnored private var isMakingRipples = false
    @ObservationIgnored private var hasChanges = false
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(map: WorldMap) {
        self.map = map
        let strokes = WorldMap.land(from: map.landData)
        self.strokes = strokes
        done = (strokes ?? []).map { .stroke($0) }
    }

    var isBlank: Bool { map.landData == nil && map.drawingData == nil }
    var canUndo: Bool { isReady && !done.isEmpty }
    var canRedo: Bool { isReady && !undone.isEmpty }
    /// How large the page's points are on screen.
    var zoom: CGFloat { canvas?.zoomScale ?? 1 }

    func makeCanvas() -> MapCanvasView {
        let canvas = MapCanvasView(page: MapPageView(ink: map.drawingData))
        canvas.onStroke = { [weak self] in self?.add($0) }
        self.canvas = canvas
        canvas.page.styleRipples(ripples)
        workOutLand()
        return canvas
    }

    /// Works out the land from all of its strokes, off the main thread as a large map takes a moment.
    private func workOutLand() {
        isReady = false
        canvas?.isReady = false
        Task {
            stages = await Self.stages(of: strokes ?? [])
            isReady = true
            canvas?.isReady = true
            showLand()
        }
    }

    @concurrent
    private static func stages(of strokes: [LandStroke]) async -> [CGPath] {
        Landmass.stages(of: strokes, last: stagesKept)
    }

    private func showLand() {
        canvas?.land = stages.last ?? CGMutablePath()
        ripplesAreCurrent = false
        updateRipples()
    }

    // MARK: Ripples

    var ripples: RippleStyle { map.ripples }

    /// Changes the ripples off every coast of the map, drawn already or yet to be. Changes in quick
    /// succession, as while dragging a slider, are undone as one.
    func setRipples(_ style: RippleStyle) {
        let old = ripples
        guard isReady, style != old else { return }
        let isSameDrag = Date().timeIntervalSince(ripplesChanged) < 1
        ripplesChanged = Date()
        if isSameDrag, undone.isEmpty, case .ripples(let start, _) = done.last {
            done[done.count - 1] = .ripples(from: start, to: style)
        } else {
            done.append(.ripples(from: old, to: style))
        }
        undone = []
        apply(style)
    }

    private func apply(_ style: RippleStyle) {
        if style.spread != ripples.spread { ripplesAreCurrent = false }
        map.ripples = style
        canvas?.page.styleRipples(style)
        updateRipples()
        changed()
    }

    /// Works out every line, however many show, so changing how many is instant. If the land or
    /// spread changes meanwhile it goes again afterwards, so lines keep up with a slider being dragged.
    private func updateRipples() {
        guard ripples.count > 0, !ripplesAreCurrent, !isMakingRipples else { return }
        isMakingRipples = true
        Task {
            while !ripplesAreCurrent, let current = canvas?.land {
                ripplesAreCurrent = true
                // Safe to use off the main thread, as a path is never changed once it's the map's land.
                nonisolated(unsafe) let land = current
                let lines = await Self.ripples(around: land, spread: ripples.spread)
                canvas?.page.showRipples(lines, around: land)
            }
            isMakingRipples = false
        }
    }

    @concurrent
    private static func ripples(around land: CGPath, spread: Double) async -> [CGPath] {
        CoastRipples.lines(around: land, spread: spread)
    }

    // MARK: Changes

    func undo() {
        guard canUndo, let change = done.popLast() else { return }
        undone.append(change)
        ripplesChanged = .distantPast
        switch change {
        case .stroke: removeLastStroke()
        case .ripples(let old, _): apply(old)
        }
    }

    func redo() {
        guard canRedo, let change = undone.popLast() else { return }
        done.append(change)
        ripplesChanged = .distantPast
        switch change {
        case .stroke(let stroke): append(stroke)
        case .ripples(_, let new): apply(new)
        }
    }

    private func add(_ stroke: LandStroke) {
        undone = []
        done.append(.stroke(stroke))
        append(stroke)
    }

    private func append(_ stroke: LandStroke) {
        strokes?.append(stroke)
        stages.append(Landmass.applying(stroke, to: stages.last ?? CGMutablePath()))
        if stages.count > Self.stagesKept { stages.removeFirst() }
        showLand()
        changed()
    }

    private func removeLastStroke() {
        strokes?.removeLast()
        stages.removeLast()
        changed()
        guard stages.isEmpty, strokes?.isEmpty == false else { return showLand() }
        workOutLand()
    }

    private func changed() {
        hasChanges = true
        saveSoon()
    }

    // MARK: Saving

    /// Saves the map now if it has changed.
    func save() {
        pendingSave?.cancel()
        guard hasChanges, let strokes, !map.isDeleted else { return }
        hasChanges = false
        map.setLand(strokes)
        try? map.modelContext?.save()
    }

    /// Saves when the editor closes. A map left blank is discarded.
    func finish() {
        save()
        guard !map.isDeleted, isBlank else { return }
        map.modelContext?.delete(map)
    }

    /// Saves a second after the last change.
    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }
}

/// The map canvas in SwiftUI.
struct MapCanvas: UIViewRepresentable {
    let controller: MapCanvasController
    let mode: MapMode
    let tool: MapTool
    let brush: LandBrush

    func makeUIView(context: Context) -> MapCanvasView { controller.makeCanvas() }

    func updateUIView(_ canvas: MapCanvasView, context: Context) {
        canvas.mode = mode
        canvas.tool = tool
        canvas.brush = brush
    }
}

/// Pans and zooms the page, and turns drags into strokes when drawing. It opens with the page
/// covering the whole view; zoomed out, the whole page shows, centred on the margin.
final class MapCanvasView: UIScrollView, UIScrollViewDelegate {
    let page: MapPageView
    /// The finished land, which strokes under way add to or take from.
    var land: CGPath = CGMutablePath() {
        didSet { page.showLand(land) }
    }
    /// Whether the land has been worked out and can be drawn on.
    var isReady = false
    var tool = MapTool.land
    var brush = LandBrush()
    var mode = MapMode.draw {
        didSet { panGestureRecognizer.minimumNumberOfTouches = mode == .pan ? 1 : 2 }
    }
    /// Called with each finished stroke.
    var onStroke: ((LandStroke) -> Void)?

    private static let closestZoom: CGFloat = 8
    /// How far a finger draws, on screen, before a second finger can no longer turn it into a pinch.
    private static let commitDistance: CGFloat = 24

    private var fittedSize = CGSize.zero
    /// The zoom at which the page just covers the view.
    private var coverZoom: CGFloat = 1

    private var drawingTouch: UITouch?
    private var stroke = LandStroke(brush: LandBrush())
    private var strokeOutline = Coastline.LiveOutline()
    private var strokeStart = CGPoint.zero
    /// Whether the stroke is certain, so panning and zooming are held off until it ends.
    private var isCommitted = false

    init(page: MapPageView) {
        self.page = page
        super.init(frame: .zero)
        delegate = self
        backgroundColor = UIColor(Color.odinParchmentDeep)
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        bouncesZoom = false
        scrollsToTop = false
        isMultipleTouchEnabled = true
        panGestureRecognizer.minimumNumberOfTouches = 2
        addSubview(page)
        contentSize = MapPage.size
    }

    required init?(coder: NSCoder) {
        fatalError("MapCanvasView is made in code")
    }

    // MARK: Drawing

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isReady, mode == .draw, let touch = touches.first(where: { $0.type == .pencil }) ?? touches.first else { return }
        // The pencil takes over from a palm that landed first.
        let isPencil = touch.type == .pencil
        guard drawingTouch == nil || (isPencil && drawingTouch?.type != .pencil) else { return }
        drawingTouch = touch
        stroke = LandStroke(brush: brush, isEraser: tool == .eraser)
        strokeOutline = Coastline.LiveOutline()
        strokeStart = touch.location(in: window)
        setCommitted(isPencil)
        extendStroke(with: touch, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drawingTouch, touches.contains(drawingTouch) else { return }
        extendStroke(with: drawingTouch, event: event)
        let place = drawingTouch.location(in: window)
        guard !isCommitted, hypot(place.x - strokeStart.x, place.y - strokeStart.y) > Self.commitDistance else { return }
        setCommitted(true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drawingTouch, touches.contains(drawingTouch) else { return }
        extendStroke(with: drawingTouch, event: event)
        endStroke(keeping: true)
    }

    /// Comes when a second finger starts a pinch, which must leave no mark behind, or when the
    /// system interrupts, which must not lose any.
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let drawingTouch, touches.contains(drawingTouch) else { return }
        endStroke(keeping: isCommitted)
    }

    private func extendStroke(with touch: UITouch, event: UIEvent?) {
        for step in event?.coalescedTouches(for: touch) ?? [touch] {
            stroke.add(step.preciseLocation(in: page))
        }
        let outline = strokeOutline.outline(of: stroke)
        guard stroke.isEraser else { return page.showStroke(outline) }
        page.showLand(land.subtracting(outline))
    }

    private func endStroke(keeping isKept: Bool) {
        drawingTouch = nil
        setCommitted(false)
        guard isKept else { return page.showLand(land) }
        onStroke?(stroke)
    }

    private func setCommitted(_ committed: Bool) {
        isCommitted = committed
        panGestureRecognizer.isEnabled = !committed
        pinchGestureRecognizer?.isEnabled = !committed
    }

    // MARK: Zooming

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { page }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centrePage() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != fittedSize else { return }
        fitPage()
    }

    /// Fits the page to a new view size (first shown, folded, unfolded, turned), keeping how far in
    /// the user had zoomed and the middle of what they were looking at.
    private func fitPage() {
        let size = MapPage.size
        let isFirst = fittedSize == .zero
        let closeness = isFirst ? 1 : zoomScale / coverZoom
        let middle = isFirst ? CGPoint(x: size.width / 2, y: size.height / 2) : CGPoint(
            x: (contentOffset.x + fittedSize.width / 2) / zoomScale,
            y: (contentOffset.y + fittedSize.height / 2) / zoomScale
        )
        fittedSize = bounds.size

        let whole = min(bounds.width / size.width, bounds.height / size.height)
        coverZoom = max(bounds.width / size.width, bounds.height / size.height)
        minimumZoomScale = whole
        maximumZoomScale = coverZoom * Self.closestZoom
        zoomScale = max(coverZoom * closeness, whole)

        centrePage()
        contentOffset = CGPoint(
            x: offset(centring: middle.x * zoomScale, view: bounds.width, content: contentSize.width, inset: contentInset.left),
            y: offset(centring: middle.y * zoomScale, view: bounds.height, content: contentSize.height, inset: contentInset.top)
        )
    }

    /// The scroll offset along one axis that puts `point` mid-view, kept within the page's margins.
    private func offset(centring point: CGFloat, view: CGFloat, content: CGFloat, inset: CGFloat) -> CGFloat {
        max(min(point - view / 2, content - view + inset), -inset)
    }

    /// Centres the page where it's smaller than the view. It must never change the view's own size.
    private func centrePage() {
        let side = max((bounds.width - MapPage.size.width * zoomScale) / 2, 0)
        let above = max((bounds.height - MapPage.size.height * zoomScale) / 2, 0)
        let inset = UIEdgeInsets(top: above, left: side, bottom: above, right: side)
        if inset != contentInset { contentInset = inset }
    }
}
