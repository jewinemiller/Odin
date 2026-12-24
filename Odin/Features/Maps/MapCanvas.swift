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
    /// The rest of the map's land, which it cuts through; nil until that's been worked out.
    var surroundings: CGPath?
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
    let island: Int?
    let adding: RiverAddition?

    var points: [CGPoint] { network.channels.indices.contains(channel) ? network.channels[channel].points : [] }
    /// Where the channel the controls are for really runs.
    var course: [RiverPlace] { points.count > 1 ? network.courses[channel] : [] }
    var selectedIsland: PlacedIsland? { island.flatMap { placedIsland($0) } }

    /// One of that channel's islands.
    func placedIsland(_ index: Int) -> PlacedIsland? {
        guard network.islands.indices.contains(channel), network.islands[channel].indices.contains(index) else { return nil }
        return network.islands[channel][index]
    }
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
    @ObservationIgnored private var stages: [CGPath] = []
    private nonisolated static let stagesKept = 30
    /// False while the land is being worked out from all of its strokes; nothing can change then.
    private var isReady = false
    /// Counts what's worked out off the main thread, so results no longer wanted are dropped.
    @ObservationIgnored private var workCount = 0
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
        canvas.onDrawIsland = { [weak self] line in self?.changeRiver { $0.addIsland(drawn: line) } }
        canvas.onIsland = { [weak self] in self?.setIsland($0, to: $1, isFinal: $2) }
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
        canvas?.page.showLand(canvas?.land ?? CGMutablePath())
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
            let river = RiverNetwork(stroke.channels)
            let isOnIsland = river.island(near: place, reach: 0) != nil
            let distances = river.courses.joined().map { (point: $0.point, distance: isOnIsland ? 0 : max($0.point.distance(to: place) - $0.brush.width / 2, 0)) }
            guard let nearest = distances.min(by: { $0.distance < $1.distance }) else { continue }
            // Land drawn over a river hides it, unless it's an island. Of rivers that cross, the latest is picked.
            guard nearest.distance < reach, nearest.distance <= found?.distance ?? reach,
                  isOnIsland || !land.contains(nearest.point) || river.island(near: nearest.point, reach: 1) != nil else { continue }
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
            let surroundings = await Self.stages(of: others).last ?? CGMutablePath()
            guard work == workCount else { return }
            editedRiver?.surroundings = surroundings
            endWork()
            showRiver()
        }
    }

    /// Follows points as they're set; `isFinal` once the finger lifts.
    private func setRiverPoints(_ points: [CGPoint], selected: Int?, isFinal: Bool) {
        guard !isFinal else { return changeRiver { $0.move(to: points, held: selected) } }
        river.select(point: selected)
        showRiver(as: river.moving(to: points, held: selected))
    }

    /// Follows a branch as it's placed.
    private func setBranch(from start: CGPoint, to end: CGPoint?, isFinal: Bool) {
        guard !isFinal else { return changeRiver { $0.addBranch(from: start, to: end) } }
        showRiver(as: river.branching(from: start, to: end))
    }

    /// Follows an island as it's moved, resized or reshaped.
    private func setIsland(_ index: Int, to island: RiverIsland, isFinal: Bool) {
        guard !isFinal else { return changeRiver { $0.change(island: index, to: island) } }
        showRiver(as: river.changing(island: index, to: island))
    }

    /// Shows the river as it is, or as it would be with a change under way.
    private func showRiver(as preview: RiverNetwork? = nil) {
        guard let canvas else { return }
        let network = preview ?? river.network
        canvas.river = ShownRiver(network: network, channel: river.channel, segment: river.segment, point: river.point, island: river.island, adding: river.adding)
        guard let first = network.channels.first, first.points.count > 1 else { return canvas.page.showLand(canvas.land) }
        // Until an edited river's surroundings are worked out the map shows it as it was.
        guard let land = editedRiver == nil ? canvas.land : editedRiver?.surroundings else { return }
        canvas.page.showLand(RiverBanks.cut(network, through: land))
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
    let brush: LandBrush
    /// How much of the canvas's foot is covered by controls.
    let roomBelow: CGFloat

    func makeUIView(context: Context) -> MapCanvasView { controller.makeCanvas() }

    func updateUIView(_ canvas: MapCanvasView, context: Context) {
        canvas.mode = mode
        canvas.tool = tool
        canvas.brush = brush
        canvas.roomBelow = roomBelow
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
    /// Called with the line drawn round a new island, or where one was tapped.
    var onDrawIsland: (([CGPoint]) -> Void)?
    /// Called as one of the channel's islands is moved, resized, reshaped or tapped, and whether that's done.
    var onIsland: ((Int, RiverIsland, Bool) -> Void)?
    /// Called with the river's points as one is set, moved or tapped, which one, and whether that's done.
    var onWaypoints: (([CGPoint], Int?, Bool) -> Void)?
    /// How much of the view's foot is covered; the page can be scrolled clear of it.
    var roomBelow: CGFloat = 0 {
        didSet { if roomBelow != oldValue { makeRoomBelow() } }
    }

    private static let closestZoom: CGFloat = 8
    /// How far a finger draws, on screen, before a second finger can no longer turn it into a pinch.
    private static let commitDistance: CGFloat = 24

    /// How near a touch must be to a river's point, on screen, to pick it up.
    private static let waypointReach: CGFloat = 24
    /// How far a point must be dragged, on screen, to move rather than only be selected.
    private static let dragDistance: CGFloat = 6
    /// How near a point it must be, on screen, to pick that up rather than the island it's on.
    private static let pointOnIslandReach: CGFloat = 12
    /// How near it must be to a point of the selected island's edge, on screen, to pick that up.
    private static let edgeReach: CGFloat = 16
    /// How near it must be to an island, on screen, to pick that up.
    private static let islandReach: CGFloat = 6
    /// How near it must be to a river, on screen, to pick that up.
    private static let riverReach: CGFloat = 14

    private var fittedSize = CGSize.zero
    /// The zoom at which the page just covers the view.
    private var coverZoom: CGFloat = 1

    private var drawingTouch: UITouch?
    private var stroke = LandStroke(brush: LandBrush())
    private var strokeOutline = Coastline.LiveOutline()
    private var strokeStart = CGPoint.zero
    /// Which of the river's points is being set or moved, and what they were before.
    private var heldWaypoint: Int?
    /// Whether it follows the finger: at once if it's new, or once an existing point is dragged.
    private var isMovingWaypoint = false
    private var waypointsBefore: [CGPoint] = []
    /// What's under a touch, picked if the finger lifts.
    private var touchedTarget: RiverTarget?
    /// The branch being placed.
    private var placedBranch: (start: CGPoint, end: CGPoint?)?
    /// The line drawn so far round a new island.
    private var drawnIsland: [CGPoint]?
    /// The island being moved, resized or reshaped, as it was, and as it is once it's dragged.
    private var heldIsland: HeldIsland?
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

    private struct HeldIsland {
        let index: Int
        let grip: IslandGrip
        let original: PlacedIsland
        let start: CGPoint
        var changed: RiverIsland?
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isReady, mode == .draw, let touch = touches.first(where: { $0.type == .pencil }) ?? touches.first else { return }
        // The pencil takes over from a palm that landed first.
        let isPencil = touch.type == .pencil
        guard drawingTouch == nil || (isPencil && drawingTouch?.type != .pencil) else { return }
        if drawingTouch != nil { endStroke(keeping: false) }
        drawingTouch = touch
        if tool == .river { touchRiver(at: touch.preciseLocation(in: page)) }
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

    /// Finds what a touch with the river tool is on: with no river under way, a finished one to
    /// change; otherwise an island, one of the channel's points, or the channel between them, which sets a new
    /// point there, or another channel, to change that instead. Anywhere else sets a point at its end.
    private func touchRiver(at place: CGPoint) {
        guard let river, !waypoints.isEmpty else {
            touchedTarget = riverAt?(place, Self.riverReach / zoomScale).map { .river($0) }
            if touchedTarget == nil { holdNewPoint(at: place, index: 0) }
            return
        }
        let nearest = river.network.nearest(to: place)
        if river.adding == .island {
            drawnIsland = [place]
            return
        }
        if river.adding == .branch {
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
        if holdIsland(at: place) { return }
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

    /// Picks up a handle of the selected island, or an island. Returns whether there was one, and no
    /// point of the river nearer.
    private func holdIsland(at place: CGPoint) -> Bool {
        guard let river else { return false }
        func distance(_ point: CGPoint) -> CGFloat { point.distance(to: place) * zoomScale }
        let toPoint = river.network.channels.flatMap(\.points).map(distance).min() ?? .infinity
        if let index = river.island, let island = river.selectedIsland {
            var handles = [(grip: IslandGrip.size, distance: distance(island.sizeHandle(zoom: zoomScale)), reach: Self.waypointReach)]
            if island.canReshape(zoom: zoomScale) {
                handles += island.edge.enumerated().map { (grip: .edge($0.offset), distance: distance($0.element), reach: Self.edgeReach) }
            }
            let inReach = handles.filter { $0.distance < min($0.reach, toPoint) }
            if let nearest = inReach.min(by: { $0.distance < $1.distance }) {
                heldIsland = HeldIsland(index: index, grip: nearest.grip, original: island, start: place)
                return true
            }
        }
        guard toPoint > Self.pointOnIslandReach, let found = river.network.island(near: place, reach: Self.islandReach / zoomScale),
              let island = river.network.islands[found.channel][found.index] else { return false }
        if found.channel != river.channel { onPick?(.channel(found.channel)) }
        heldIsland = HeldIsland(index: found.index, grip: .body, original: island, start: place)
        return true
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
        if let line = drawnIsland {
            guard isDragged || line.count > 1 else { return }
            for step in event?.coalescedTouches(for: touch) ?? [touch] { drawnIsland?.append(step.preciseLocation(in: page)) }
            page.showIslandLine(drawnIsland ?? line, zoom: zoomScale)
            return
        }
        if let held = heldIsland {
            guard isDragged || held.changed != nil else { return }
            let place = touch.preciseLocation(in: page)
            let changed = held.original.dragged(held.grip, from: held.start, to: place)
            heldIsland?.changed = changed
            onIsland?(held.index, changed, false)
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
        guard stroke.isEraser else { return page.showStroke(outline) }
        page.showLand(land.subtracting(outline))
    }

    private func endStroke(keeping isKept: Bool) {
        drawingTouch = nil
        setCommitted(false)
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
        if let line = drawnIsland {
            drawnIsland = nil
            guard isKept else { return showRiverMarks() }
            onDrawIsland?(line)
            return
        }
        if let held = heldIsland {
            heldIsland = nil
            let island = isKept ? held.changed : nil
            onIsland?(held.index, island ?? held.original.island, isKept)
            return
        }
        if let held = heldWaypoint {
            heldWaypoint = nil
            onWaypoints?(isKept ? waypoints : waypointsBefore, isKept ? held : nil, isKept)
            return
        }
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

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centrePage()
        if river != nil { showRiverMarks() }
    }

    private func showRiverMarks() { page.showRiver(river, zoom: zoomScale) }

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
