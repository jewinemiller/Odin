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
    case river = "River"
}

/// Something done to a map that can be undone and redone.
private enum MapChange {
    case stroke(LandStroke)
    case ripples(from: RippleStyle, to: RippleStyle)
    /// A river taken from its place among the strokes and put back changed as the latest of them, or
    /// deleted when `to` is nil.
    case river(index: Int, from: LandStroke, to: LandStroke?)
}

/// A river of the map picked up to be changed.
private struct EditedRiver {
    let index: Int
    let original: LandStroke
    /// The rest of the map, which it cuts through; nil until that's been worked out.
    var surroundings: MapGround?
}

/// Something of a river that can be tapped.
enum RiverTarget {
    /// A finished river, as an index into the map's strokes.
    case river(Int)
    /// Another channel of the river under way.
    case channel(Int)
    case segment(Int, channel: Int)
}

/// The river under way as the canvas shows it, and what of it the controls are for.
struct ShownRiver {
    let network: RiverNetwork
    let channel: Int
    let segment: Int?
    let point: Int?
    let isAddingBranch: Bool
    let isPainting: Bool

    var points: [CGPoint] { network.channels.indices.contains(channel) ? network.channels[channel].points : [] }
    /// Where the channel the controls are for really runs.
    var course: [RiverPlace] { points.count > 1 ? network.courses[channel] : [] }
}

/// The river under way while it's being drawn on: the map with it, and how far what's drawn can go.
struct PaintedRiver {
    let ground: MapGround
    let reach: CGPath
    let lake: CGPath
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
    /// The river under way. It joins the map's land as one stroke when it's finished.
    private(set) var river = RiverDraft()
    /// The river of the map being changed; nil when the one under way is new.
    private var editedRiver: EditedRiver?
    /// When the ripples last changed, to tell one drag of a slider from the next.
    @ObservationIgnored private var ripplesChanged = Date.distantPast

    @ObservationIgnored let map: WorldMap
    @ObservationIgnored private weak var canvas: MapCanvasView?
    /// The land after each of the latest strokes, so undoing one doesn't work out the map again.
    @ObservationIgnored private var stages: [MapGround] = []
    private nonisolated static let stagesKept = 30
    /// False while the land is being worked out from all of its strokes; nothing can change then.
    private var isReady = false
    /// Counts what's worked out off the main thread, so results no longer wanted are dropped.
    @ObservationIgnored private var workCount = 0
    /// Whether the latest ripple lines worked out, or being worked out, suit the land and style as they are.
    @ObservationIgnored private var ripplesAreCurrent = false
    @ObservationIgnored private var isMakingRipples = false
    @ObservationIgnored private var knownWater: (channels: [RiverChannel], water: RiverBanks.Water)?
    /// The map's rivers apart from the one under way, once something is first set near them.
    @ObservationIgnored private var otherRivers: [RiverNetwork]?
    /// How near a river's end must be to a coast or another river, on screen, to be brought to it.
    private static let snapReach: Double = 12
    @ObservationIgnored private var hasChanges = false
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(map: WorldMap) {
        self.map = map
        let strokes = WorldMap.land(from: map.landData)
        self.strokes = strokes
        done = (strokes ?? []).map { .stroke($0) }
    }

    var isBlank: Bool { map.landData == nil && map.drawingData == nil }
    var canUndo: Bool { isReady && !(done.isEmpty && river.isEmpty) }
    var canRedo: Bool { isReady && (river.hasUndone || river.isEmpty && !undone.isEmpty) }
    /// How large the page's points are on screen.
    var zoom: CGFloat { canvas?.zoomScale ?? 1 }

    func makeCanvas() -> MapCanvasView {
        let canvas = MapCanvasView(page: MapPageView(ink: map.drawingData))
        canvas.onStroke = { [weak self] in self?.add($0) }
        canvas.onWaypoints = { [weak self] in self?.setRiverPoints($0, selected: $1, isFinal: $2) }
        canvas.riverAt = { [weak self] in self?.riverIndex(at: $0, reach: $1) }
        canvas.onPick = { [weak self] in self?.pick($0) }
        canvas.onBranch = { [weak self] in self?.setBranch(from: $0, to: $1, isFinal: $2) }
        canvas.onPaint = { [weak self] stroke in self?.changeRiver { $0.paint(stroke) } }
        canvas.onPlace = { [weak self] in self?.place($0, at: $1, brush: $2) }
        self.canvas = canvas
        canvas.page.styleRipples(ripples)
        workOutLand()
        return canvas
    }

    /// Works out the land from all of its strokes, off the main thread as a large map takes a moment.
    private func workOutLand() {
        let work = beginWork()
        Task {
            let stages = await Self.stages(of: strokes ?? [])
            guard work == workCount else { return }
            self.stages = stages
            endWork()
            showLand()
        }
    }

    /// Holds off changes to the map while something is worked out. Starting anything new drops what
    /// was being worked out before.
    private func beginWork() -> Int {
        workCount += 1
        isReady = false
        canvas?.isReady = false
        return workCount
    }

    private func endWork() {
        workCount += 1
        isReady = true
        canvas?.isReady = true
    }

    @concurrent
    private static func stages(of strokes: [LandStroke]) async -> [MapGround] {
        Landmass.stages(of: strokes, last: stagesKept)
    }

    private func showLand() {
        canvas?.ground = stages.last ?? MapGround()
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

    // MARK: River

    /// The settings of the river, branch or segment the controls are for.
    var riverSettings: RiverSettings {
        get { river.settings }
        set { changeRiver { $0.change(to: newValue) } }
    }

    /// Changes the river under way, or what of it the controls are for, and shows it.
    func changeRiver(_ change: (inout RiverDraft) -> Void) {
        change(&river)
        showRiver()
    }

    private func pick(_ target: RiverTarget) {
        switch target {
        case .river(let index): editRiver(at: index)
        case .channel(let channel): changeRiver { $0.select(channel: channel) }
        case .segment(let segment, let channel): changeRiver { $0.select(channel: channel, segment: segment) }
        }
    }

    /// Adds the river to the map, or puts it back changed. Either way it's the latest thing on the
    /// map, so nothing drawn before covers it. With fewer than two points it's dropped.
    func finishRiver() {
        guard let stroke = river.stroke else { return cancelRiver() }
        guard let edited = editedRiver else {
            clearRiver()
            return add(stroke)
        }
        // Putting back the same river still brings it out from under any land over it.
        guard stroke != edited.original || edited.index != (strokes?.count ?? 0) - 1 else { return cancelRiver() }
        clearRiver()
        change(edited, to: stroke)
    }

    /// Drops a new river, or the changes to one being edited.
    func cancelRiver() {
        guard !river.isEmpty || river.hasUndone else { return }
        if editedRiver != nil { endWork() }
        clearRiver()
        canvas?.page.show(canvas?.ground ?? MapGround())
    }

    func deleteRiver() {
        guard let edited = editedRiver else { return }
        clearRiver()
        change(edited, to: nil)
    }

    private func clearRiver() {
        river = RiverDraft()
        editedRiver = nil
        canvas?.river = nil
        otherRivers = nil
    }

    private func change(_ edited: EditedRiver, to stroke: LandStroke?) {
        undone = []
        done.append(.river(index: edited.index, from: edited.original, to: stroke))
        replaceRiver(at: edited.index, with: stroke)
    }

    private func replaceRiver(at index: Int, with stroke: LandStroke?) {
        strokes?.remove(at: index)
        if let stroke { strokes?.append(stroke) }
        changed()
        workOutLand()
    }

    /// Undoes `replaceRiver`.
    private func restoreRiver(_ original: LandStroke, at index: Int, from stroke: LandStroke?) {
        if stroke != nil { strokes?.removeLast() }
        strokes?.insert(original, at: index)
        changed()
        workOutLand()
    }

    /// The nearest river that can be seen within reach of a place, as an index into the strokes.
    private func riverIndex(at place: CGPoint, reach: CGFloat) -> Int? {
        guard let strokes, let land = canvas?.land else { return nil }
        var found: (index: Int, distance: CGFloat)?
        for (index, stroke) in strokes.enumerated() where stroke.river != nil {
            let distances = RiverNetwork(stroke.channels).courses.joined().map { (point: $0.point, distance: max($0.point.distance(to: place) - $0.brush.width / 2, 0)) }
            guard let nearest = distances.min(by: { $0.distance < $1.distance }) else { continue }
            // Land drawn over a river hides it, unless it's an island. Of rivers that cross, the latest is picked.
            guard nearest.distance < reach, nearest.distance <= found?.distance ?? reach,
                  !land.contains(nearest.point) || RiverPaint(stroke.paint).hasLand(at: nearest.point) else { continue }
            found = (index, nearest.distance)
        }
        return found?.index
    }

    /// Picks up a river of the map, with its points and settings, to be changed.
    private func editRiver(at index: Int) {
        guard isReady, river.isEmpty, let strokes else { return }
        editedRiver = EditedRiver(index: index, original: strokes[index])
        river = RiverDraft(changing: strokes[index])
        showRiver()

        let work = beginWork()
        Task {
            var others = strokes
            others.remove(at: index)
            let surroundings = await Self.stages(of: others).last ?? MapGround()
            guard work == workCount else { return }
            editedRiver?.surroundings = surroundings
            endWork()
            showRiver()
        }
    }

    /// Follows points as they're set; `isFinal` once the finger lifts.
    private func setRiverPoints(_ points: [CGPoint], selected: Int?, isFinal: Bool) {
        let (points, outflow) = snapped(points, held: selected)
        guard !isFinal else { return changeRiver { $0.move(to: points, held: selected, outflow: outflow) } }
        river.select(point: selected)
        showRiver(as: river.moving(to: points, held: selected, outflow: outflow))
    }

    /// Points with an end that's being set brought to another river or a coast, if one is near
    /// enough on screen, and the way that river flows there.
    private func snapped(_ points: [CGPoint], held: Int?) -> ([CGPoint], outflow: CGVector?) {
        guard let held, points != river.points, held == points.count - 1 || (held == 0 && !river.isBranch),
              let ground = editedRiver == nil ? canvas?.ground : editedRiver?.surroundings else { return (points, nil) }
        let reach = Self.snapReach / zoom
        var points = points
        if let join = join(near: points[held], reach: reach, land: ground.land) {
            points[held] = join.point
            return (points, join.flow)
        }
        if let mouth = Coastline.mouth(near: points[held], reach: reach, width: river.settings.brush.width, land: ground.land) { points[held] = mouth }
        return (points, nil)
    }

    /// The middle of the nearest other river, if a place is within reach of its water.
    private func join(near place: CGPoint, reach: Double, land: CGPath) -> (point: CGPoint, flow: CGVector)? {
        let others = otherRivers ?? (strokes ?? []).enumerated()
            .filter { $0.element.river != nil && $0.offset != editedRiver?.index }
            .map { RiverNetwork($0.element.channels) }
        otherRivers = others
        let near = others.compactMap { other in other.nearest(to: place).map { (river: other, channel: $0.channel, place: $0.place) } }
        guard let nearest = near.min(by: { $0.place.point.distance(to: place) < $1.place.point.distance(to: place) }),
              nearest.place.point.distance(to: place) - nearest.place.brush.width / 2 < reach, !land.contains(nearest.place.point) else { return nil }
        return (nearest.place.point, nearest.river.flow(of: nearest.channel, at: nearest.place))
    }

    /// Sets something that's placed on the river with a tap.
    private func place(_ tool: RiverPaintTool, at place: CGPoint, brush: LandBrush) {
        let reach = Self.snapReach / zoom
        changeRiver { tool == .waterfall ? $0.toggleFall(at: place, reach: reach) : $0.addOxbow(at: place, brush: brush) }
    }

    /// Follows a branch as it's placed.
    private func setBranch(from start: CGPoint, to end: CGPoint?, isFinal: Bool) {
        guard !isFinal else { return changeRiver { $0.addBranch(from: start, to: end) } }
        showRiver(as: river.branching(from: start, to: end))
    }

    /// Shows the river as it is, or as it would be with a change under way.
    private func showRiver(as preview: RiverNetwork? = nil) {
        guard let canvas else { return }
        let network = preview ?? river.network
        canvas.river = ShownRiver(network: network, channel: river.channel, segment: river.segment, point: river.point, isAddingBranch: river.isAddingBranch, isPainting: river.isPainting)
        guard let first = network.channels.first, first.points.count > 1 else { return canvas.page.show(canvas.ground) }
        // Until an edited river's surroundings are worked out the map shows it as it was.
        guard let ground = editedRiver == nil ? canvas.ground : editedRiver?.surroundings else { return }
        let water = riverWater(of: network, withReach: river.isPainting || !network.paint.isEmpty)
        let cut = RiverBanks.cut(network, through: ground, water: water)
        if river.isPainting, let reach = water.reach { canvas.painted = PaintedRiver(ground: cut, reach: reach, lake: network.paint.lake) }
        canvas.page.show(cut)
    }

    /// The water of the river under way, kept until its course changes, as while it's drawn on.
    private func riverWater(of network: RiverNetwork, withReach: Bool) -> RiverBanks.Water {
        if let known = knownWater, known.channels == network.channels, known.water.reach != nil || !withReach { return known.water }
        let water = RiverBanks.water(of: network, withReach: withReach)
        knownWater = (network.channels, water)
        return water
    }

    // MARK: Changes

    /// Undoes the last change to a river under way, or the last change to the map.
    func undo() {
        if river.canUndo { return changeRiver { $0.undo() } }
        // A river being edited is back as it was.
        if editedRiver != nil { return cancelRiver() }
        guard canUndo, let change = done.popLast() else { return }
        undone.append(change)
        ripplesChanged = .distantPast
        switch change {
        case .stroke: removeLastStroke()
        case .ripples(let old, _): apply(old)
        case .river(let index, let old, let new): restoreRiver(old, at: index, from: new)
        }
    }

    func redo() {
        if river.hasUndone { return changeRiver { $0.redo() } }
        guard canRedo, let change = undone.popLast() else { return }
        done.append(change)
        ripplesChanged = .distantPast
        switch change {
        case .stroke(let stroke): append(stroke)
        case .ripples(_, let new): apply(new)
        case .river(let index, _, let new): replaceRiver(at: index, with: new)
        }
    }

    private func add(_ stroke: LandStroke) {
        undone = []
        done.append(.stroke(stroke))
        append(stroke)
    }

    private func append(_ stroke: LandStroke) {
        strokes?.append(stroke)
        stages.append(Landmass.applying(stroke, to: stages.last ?? MapGround()))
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

    /// Saves when the editor closes, with any river under way. A map left blank is discarded.
    func finish() {
        finishRiver()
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
    /// Of the land brush and the eraser, or the one for drawing on a river.
    let brush: LandBrush
    let paintTool: RiverPaintTool
    /// How much of the canvas's foot is covered by controls.
    let roomBelow: CGFloat

    func makeUIView(context: Context) -> MapCanvasView { controller.makeCanvas() }

    func updateUIView(_ canvas: MapCanvasView, context: Context) {
        canvas.mode = mode
        canvas.tool = tool
        canvas.brush = brush
        canvas.paintTool = paintTool
        canvas.roomBelow = roomBelow
    }
}

/// Pans and zooms the page, and turns drags into strokes when drawing. It opens with the page
/// covering the whole view; zoomed out, the whole page shows, centred on the margin.
final class MapCanvasView: UIScrollView, UIScrollViewDelegate {
    let page: MapPageView
    /// The finished map, which strokes under way add to or take from.
    var ground = MapGround() {
        didSet { page.show(ground) }
    }
    var land: CGPath { ground.land }
    /// Whether the land has been worked out and can be drawn on.
    var isReady = false
    var tool = MapTool.land
    var brush = LandBrush()
    var paintTool = RiverPaintTool.land
    var mode = MapMode.draw {
        didSet { panGestureRecognizer.minimumNumberOfTouches = mode == .pan ? 1 : 2 }
    }
    /// Called with each finished stroke.
    var onStroke: ((LandStroke) -> Void)?
    /// Called with each finished stroke drawn on the river under way.
    var onPaint: ((LandStroke) -> Void)?
    /// Called with what's placed on that river with a tap, where, and the brush for it.
    var onPlace: ((RiverPaintTool, CGPoint, LandBrush) -> Void)?
    var painted: PaintedRiver?
    /// The river under way. While one of its segments is chosen, touches pick segments and leave its
    /// points alone.
    var river: ShownRiver? {
        didSet {
            waypoints = river?.points ?? []
            showRiverMarks()
        }
    }
    /// The points of the river's channel being changed.
    private var waypoints: [CGPoint] = []
    /// Finds a finished river within reach of a place on the page.
    var riverAt: ((CGPoint, CGFloat) -> Int?)?
    /// Called when a finished river, or another part of the one under way, is tapped.
    var onPick: ((RiverTarget) -> Void)?
    /// Called as a branch is placed, with where it starts, where it ends once that's known, and
    /// whether that's done.
    var onBranch: ((CGPoint, CGPoint?, Bool) -> Void)?
    /// Called with the river's points as one is set, moved or tapped, which one, and whether that's done.
    var onWaypoints: (([CGPoint], Int?, Bool) -> Void)?
    /// How much of the view's foot is covered; the page can be scrolled clear of it.
    var roomBelow: CGFloat = 0 {
        didSet { if roomBelow != oldValue { makeRoomBelow() } }
    }

    private static let closestZoom: CGFloat = 40
    /// How far a finger draws, on screen, before a second finger can no longer turn it into a pinch.
    private static let commitDistance: CGFloat = 24

    /// How near a touch must be to a river's point, on screen, to pick it up.
    private static let waypointReach: CGFloat = 24
    /// How far a point must be dragged, on screen, to move rather than only be selected.
    private static let dragDistance: CGFloat = 6
    /// How near it must be to a river, on screen, to pick that up.
    private static let riverReach: CGFloat = 14

    private var fittedSize = CGSize.zero
    /// The zoom at which the page just covers the view.
    private var coverZoom: CGFloat = 1

    private var drawingTouch: UITouch?
    private var stroke = LandStroke(brush: LandBrush())
    private var strokeOutline = Coastline.LiveOutline()
    private var strokeStart = CGPoint.zero
    /// Whether the stroke is drawn on the river under way.
    private var isPaintStroke = false
    /// Which of the river's points is being set or moved, and what they were before.
    private var heldWaypoint: Int?
    /// Whether it follows the finger: at once if it's new, or once an existing point is dragged.
    private var isMovingWaypoint = false
    private var waypointsBefore: [CGPoint] = []
    /// What's under a touch, picked if the finger lifts.
    private var touchedTarget: RiverTarget?
    /// The branch being placed.
    private var placedBranch: (start: CGPoint, end: CGPoint?)?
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
        if drawingTouch != nil { endStroke(keeping: false) }
        drawingTouch = touch
        isPaintStroke = tool == .river && river?.isPainting == true
        if tool == .river, !isPaintStroke { touchRiver(at: touch.preciseLocation(in: page)) }
        stroke = isPaintStroke
            ? LandStroke(brush: brush, isEraser: paintTool == .eraser, material: paintTool.material)
            : LandStroke(brush: brush, isEraser: tool == .eraser)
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

    /// Finds what a touch with the river tool is on: with no river under way, a finished one to
    /// change; otherwise one of the channel's points, or the channel between them, which sets a new
    /// point there, or another channel, to change that instead. Anywhere else sets a point at its end.
    private func touchRiver(at place: CGPoint) {
        guard let river, !waypoints.isEmpty else {
            touchedTarget = riverAt?(place, Self.riverReach / zoomScale).map { .river($0) }
            if touchedTarget == nil { holdNewPoint(at: place, index: 0) }
            return
        }
        let nearest = river.network.nearest(to: place)
        if river.isAddingBranch {
            // Away from the river, the touch is where the branch ends.
            let isOnRiver = nearest.map { ($0.place.point.distance(to: place) - $0.place.brush.width / 2) * zoomScale < Self.waypointReach } ?? false
            placedBranch = (place, isOnRiver ? nil : place)
            return
        }
        if river.segment != nil {
            touchedTarget = nearest.map { .segment($0.place.segment, channel: $0.channel) }
            return
        }
        func distance(_ point: CGPoint) -> CGFloat { point.distance(to: place) * zoomScale }
        let held = waypoints.indices.min { distance(waypoints[$0]) < distance(waypoints[$1]) }
        if let held, distance(waypoints[held]) < Self.waypointReach {
            return hold(held)
        }
        if let other = otherPoint(near: place) {
            onPick?(.channel(other.channel))
            return hold(other.point)
        }
        let onChannel = RiverNetwork.nearest(to: place, in: river.course).flatMap { distance($0.point) < Self.riverReach ? $0.segment + 1 : nil }
        if onChannel == nil, let nearest, nearest.channel != river.channel, distance(nearest.place.point) < Self.riverReach {
            touchedTarget = .channel(nearest.channel)
            return
        }
        holdNewPoint(at: place, index: onChannel ?? waypoints.count)
    }

    /// A point within reach on one of the river's other channels. Where a branch starts is left out,
    /// as that's a place on the channel it leaves too.
    private func otherPoint(near place: CGPoint) -> (channel: Int, point: Int)? {
        guard let river else { return nil }
        let points = river.network.channels.enumerated().filter { $0.offset != river.channel }.flatMap { index, channel in
            channel.points.indices.dropFirst(channel.origin == nil ? 0 : 1).map { (channel: index, point: $0, distance: channel.points[$0].distance(to: place) * zoomScale) }
        }
        guard let nearest = points.min(by: { $0.distance < $1.distance }), nearest.distance < Self.waypointReach else { return nil }
        return (nearest.channel, nearest.point)
    }

    /// Picks up a point, which moves once it's dragged.
    private func hold(_ index: Int) {
        waypointsBefore = waypoints
        heldWaypoint = index
        isMovingWaypoint = false
    }

    private func holdNewPoint(at place: CGPoint, index: Int) {
        waypointsBefore = waypoints
        waypoints.insert(place, at: index)
        heldWaypoint = index
        isMovingWaypoint = true
    }

    private func extendStroke(with touch: UITouch, event: UIEvent?) {
        guard touchedTarget == nil else { return }
        let place = touch.location(in: window)
        let isDragged = hypot(place.x - strokeStart.x, place.y - strokeStart.y) > Self.dragDistance
        if let branch = placedBranch {
            guard isDragged || branch.end != nil else { return }
            placedBranch?.end = touch.preciseLocation(in: page)
            onBranch?(branch.start, touch.preciseLocation(in: page), false)
            return
        }
        if let heldWaypoint {
            if isDragged { isMovingWaypoint = true }
            guard isMovingWaypoint else { return }
            waypoints[heldWaypoint] = touch.preciseLocation(in: page)
            onWaypoints?(waypoints, heldWaypoint, false)
            return
        }
        for step in event?.coalescedTouches(for: touch) ?? [touch] {
            stroke.add(step.preciseLocation(in: page))
        }
        let outline = strokeOutline.outline(of: stroke)
        if isPaintStroke { return showPaint(outline) }
        guard stroke.isEraser else { return page.showStroke(outline) }
        page.showLand(land.subtracting(outline))
    }

    /// Shows a stroke on the river as it's drawn, as far as it can go.
    private func showPaint(_ outline: CGPath) {
        guard let painted, !paintTool.isPlaced else { return }
        let land = painted.ground.land
        let within = outline.intersection(painted.reach.union(painted.lake))
        switch paintTool {
        case .land:
            page.showLand(land.union(within))
        case .eraser:
            // Away from the river it fills lakes in again.
            let filled = outline.intersection(painted.lake).subtracting(painted.reach)
            page.showLand(land.subtracting(outline.intersection(painted.reach)).union(filled))
        case .sand:
            page.showLand(land.subtracting(within))
            page.showWash(within, color: .odinSand)
        case .lake:
            page.showLand(land.subtracting(outline))
        case .marsh:
            page.showWash(outline, color: .odinReed.opacity(0.35))
        case .rapids:
            page.showWash(within, color: .odinFoam.opacity(0.6))
        case .waterfall, .oxbow:
            break
        }
    }

    private func endPaintStroke(keeping isKept: Bool) {
        isPaintStroke = false
        guard isKept, let place = stroke.points.first else { return page.show(painted?.ground ?? ground) }
        guard !paintTool.isPlaced else { onPlace?(paintTool, place, brush); return }
        onPaint?(stroke)
    }

    private func endStroke(keeping isKept: Bool) {
        drawingTouch = nil
        setCommitted(false)
        if isPaintStroke { return endPaintStroke(keeping: isKept) }
        if let target = touchedTarget {
            touchedTarget = nil
            if isKept { onPick?(target) }
            return
        }
        if let branch = placedBranch {
            placedBranch = nil
            guard isKept else { return onWaypoints?(waypoints, nil, false) ?? () }
            onBranch?(branch.start, branch.end, true)
            return
        }
        if let held = heldWaypoint {
            heldWaypoint = nil
            onWaypoints?(isKept ? waypoints : waypointsBefore, isKept ? held : nil, isKept)
            return
        }
        guard isKept else { return page.show(ground) }
        onStroke?(stroke)
    }

    private func setCommitted(_ committed: Bool) {
        isCommitted = committed
        panGestureRecognizer.isEnabled = !committed
        pinchGestureRecognizer?.isEnabled = !committed
    }

    // MARK: Zooming

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { page }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centrePage()
        page.thinCoast(zoom: zoomScale)
        if river != nil { showRiverMarks() }
    }

    /// Out of the way while drawing islands, which they'd hide.
    private func showRiverMarks() { page.showRiver(river?.isPainting == true ? nil : river, zoom: zoomScale) }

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
        let inset = UIEdgeInsets(top: above, left: side, bottom: max(above, roomBelow), right: side)
        if inset != contentInset { contentInset = inset }
    }

    /// Lets the page scroll clear of controls over its foot, and settles it back once they go.
    private func makeRoomBelow() {
        centrePage()
        let lowest = max(contentSize.height - bounds.height + contentInset.bottom, -contentInset.top)
        if contentOffset.y > lowest { contentOffset.y = lowest }
    }
}
