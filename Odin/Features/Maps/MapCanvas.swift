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

/// The river under way after one change to its points or settings.
private struct RiverStep {
    var points: [CGPoint]
    var settings: RiverSettings
    /// Whether the change was to its settings.
    var isSetting = false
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
    /// The river under way after each change to it, so those can be undone too. It joins the map's
    /// land as one stroke when it's finished.
    private var riverSteps: [RiverStep] = []
    private var undoneRiverSteps: [RiverStep] = []
    /// Which of the river's points was last set, moved or tapped.
    private var selectedPoint: Int?
    @ObservationIgnored private var riverSeed = MapCanvasController.newRiverSeed()
    /// The river of the map being changed; nil when the one under way is new.
    private var editedRiver: EditedRiver?
    /// How the river under way is drawn. Those of a new river are kept for the next.
    private var river = RiverSettings.saved {
        didSet { if editedRiver == nil, river != oldValue { RiverSettings.saved = river } }
    }
    /// The segment of the river the controls change; nil while they change the whole river.
    private(set) var selectedSegment: Int?
    /// When the river's settings last changed, to tell one drag of a slider from the next.
    @ObservationIgnored private var riverSettingsChanged = Date.distantPast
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
    var canUndo: Bool { isReady && !(done.isEmpty && riverSteps.isEmpty) }
    var canRedo: Bool { isReady && !(riverSteps.isEmpty ? undone.isEmpty && undoneRiverSteps.isEmpty : undoneRiverSteps.isEmpty) }
    /// How large the page's points are on screen.
    var zoom: CGFloat { canvas?.zoomScale ?? 1 }

    func makeCanvas() -> MapCanvasView {
        let canvas = MapCanvasView(page: MapPageView(ink: map.drawingData))
        canvas.onStroke = { [weak self] in self?.add($0) }
        canvas.onWaypoints = { [weak self] in self?.setRiverPoints($0, selected: $1, isFinal: $2) }
        canvas.riverAt = { [weak self] in self?.riverIndex(at: $0, reach: $1) }
        canvas.onPickRiver = { [weak self] in self?.editRiver(at: $0) }
        canvas.onPickSegment = { [weak self] in self?.selectSegment($0) }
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

    var riverPoints: [CGPoint] { riverSteps.last?.points ?? [] }

    var isEditingRiver: Bool { editedRiver != nil }

    var canRemovePoint: Bool { selectedPoint != nil && riverPoints.count > 2 }

    func removeSelectedPoint() {
        guard canRemovePoint, let selectedPoint else { return }
        var points = riverPoints
        river.style.removePoint(selectedPoint, of: points.count)
        points.remove(at: selectedPoint)
        setRiverPoints(points, selected: nil, isFinal: true)
    }

    // MARK: River settings

    private var segmentCount: Int { max(riverPoints.count - 1, 0) }

    /// The settings of the selected segment, or of the whole river when none is. Widening is always
    /// one segment's: the last, for the whole river.
    var shownRiver: RiverSettings {
        get {
            var shown = river
            let widened = selectedSegment ?? river.style.lastSegment(of: segmentCount)
            shown.style.widening = river.style.widening(ofSegment: widened, of: segmentCount)
            shown.style.wideningSpeed = river.style.wideningSpeed(ofSegment: widened)
            guard let selectedSegment else { return shown }
            let segment = river.style.segment(selectedSegment)
            shown.brush.width = segment.width ?? river.brush.width
            shown.brush.roughness = segment.roughness ?? river.brush.roughness
            shown.style.meander = segment.meander ?? river.style.meander
            shown.style.tributaries = segment.tributaries ?? river.style.tributaries
            shown.style.tributaryLength = segment.tributaryLength ?? river.style.tributaryLength
            return shown
        }
        set {
            let old = shownRiver
            guard newValue != old else { return }
            guard let selectedSegment else { return changeWholeRiver(from: old, to: newValue) }
            var changed = river
            changed.style.changeSegment(selectedSegment) { segment in
                if newValue.brush.width != old.brush.width { segment.width = newValue.brush.width }
                if newValue.brush.roughness != old.brush.roughness { segment.roughness = newValue.brush.roughness }
                if newValue.style.meander != old.style.meander { segment.meander = newValue.style.meander }
                if newValue.style.widening != old.style.widening { segment.widening = newValue.style.widening }
                if newValue.style.wideningSpeed != old.style.wideningSpeed { segment.wideningSpeed = newValue.style.wideningSpeed }
                if newValue.style.tributaries != old.style.tributaries { segment.tributaries = newValue.style.tributaries }
                if newValue.style.tributaryLength != old.style.tributaryLength { segment.tributaryLength = newValue.style.tributaryLength }
                segment.seed = segment.seed ?? Self.newRiverSeed()
            }
            changeRiverSettings(to: changed)
        }
    }

    /// Changing the river's widening takes the place of any its last segment has of its own.
    private func changeWholeRiver(from old: RiverSettings, to new: RiverSettings) {
        var changed = new
        changed.style.widening = river.style.widening
        changed.style.wideningSpeed = river.style.wideningSpeed
        let last = river.style.lastSegment(of: segmentCount)
        if new.style.widening != old.style.widening {
            changed.style.widening = new.style.widening
            if segmentCount > 0 { changed.style.changeSegment(last) { $0.widening = nil } }
        }
        if new.style.wideningSpeed != old.style.wideningSpeed {
            changed.style.wideningSpeed = new.style.wideningSpeed
            if segmentCount > 0 { changed.style.changeSegment(last) { $0.wideningSpeed = nil } }
        }
        changeRiverSettings(to: changed)
    }

    /// Whether it makes any difference which way the river flows.
    var riverHasDirection: Bool {
        guard segmentCount > 0 else { return false }
        return river.style.hasBranches || (0..<segmentCount).contains { river.style.widening(ofSegment: $0, of: segmentCount) > 0 }
    }

    var canSelectSegments: Bool { riverPoints.count > 1 }

    /// Whether the selected segment has any settings of its own.
    var canResetSegment: Bool { selectedSegment.map { !river.style.segment($0).isPlain } ?? false }

    /// Sets the controls to change one segment, or with nil the whole river.
    func selectSegment(_ index: Int?) {
        let isPossible = index.map { canSelectSegments && $0 < riverPoints.count - 1 } ?? true
        selectedSegment = isPossible ? index : nil
        riverSettingsChanged = .distantPast
        canvas?.selectedSegment = selectedSegment
        if selectedSegment != nil { selectRiverPoint(nil) }
    }

    /// Starts on the segment by the selected point, or else the last.
    func selectAnySegment() {
        selectSegment(max((selectedPoint ?? riverPoints.count - 1) - 1, 0))
    }

    /// Has the selected segment follow the river again.
    func resetSegment() {
        guard let selectedSegment else { return }
        var changed = river
        changed.style.changeSegment(selectedSegment) { $0 = RiverSegment() }
        riverSettingsChanged = .distantPast
        changeRiverSettings(to: changed)
        riverSettingsChanged = .distantPast
    }

    /// Changes in quick succession, as while dragging a slider, are undone as one.
    private func changeRiverSettings(to settings: RiverSettings) {
        let isSameDrag = Date().timeIntervalSince(riverSettingsChanged) < 1
        riverSettingsChanged = Date()
        river = settings
        guard !riverSteps.isEmpty else { return }
        let step = RiverStep(points: riverPoints, settings: settings, isSetting: true)
        if isSameDrag, undoneRiverSteps.isEmpty, riverSteps.last?.isSetting == true {
            riverSteps[riverSteps.count - 1] = step
        } else {
            riverSteps.append(step)
        }
        undoneRiverSteps = []
        showRiver(through: riverPoints)
    }

    // MARK: River changes

    /// Adds the river to the map, or puts it back changed. Either way it's the latest thing on the
    /// map, so nothing drawn before covers it. With fewer than two points it's dropped.
    func finishRiver() {
        guard riverPoints.count > 1 else { return cancelRiver() }
        let stroke = riverStroke(through: riverPoints, settings: river)
        guard let edited = editedRiver else {
            clearRiver()
            return add(stroke)
        }
        // Putting back the same river still brings it out from under any land over it.
        guard stroke != edited.original || edited.index != (strokes?.count ?? 0) - 1 else { return cancelRiver() }
        clearRiver()
        changeRiver(edited, to: stroke)
    }

    /// Drops a new river, or the changes to one being edited.
    func cancelRiver() {
        guard !riverSteps.isEmpty || !undoneRiverSteps.isEmpty else { return }
        if editedRiver != nil { endWork() }
        clearRiver()
        showRiver(through: [])
    }

    func deleteRiver() {
        guard let edited = editedRiver else { return }
        clearRiver()
        changeRiver(edited, to: nil)
    }

    private func clearRiver() {
        riverSteps = []
        undoneRiverSteps = []
        selectRiverPoint(nil)
        selectSegment(nil)
        riverSeed = Self.newRiverSeed()
        canvas?.waypoints = []
        canvas?.riverCourse = []
        editedRiver = nil
        river = .saved
    }

    private func changeRiver(_ edited: EditedRiver, to stroke: LandStroke?) {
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
            let distances = stroke.channels.joined().map { (point: $0.point, distance: max(hypot($0.point.x - place.x, $0.point.y - place.y) - $0.brush.width / 2, 0)) }
            guard let nearest = distances.min(by: { $0.distance < $1.distance }) else { continue }
            // Land drawn over a river hides it. Of rivers that cross, the latest is picked.
            guard nearest.distance < reach, nearest.distance <= found?.distance ?? reach, !land.contains(nearest.point) else { continue }
            found = (index, nearest.distance)
        }
        return found?.index
    }

    /// Picks up a river of the map, with its points and settings, to be changed.
    private func editRiver(at index: Int) {
        guard isReady, riverSteps.isEmpty, let strokes, let style = strokes[index].river else { return }
        let stroke = strokes[index]
        undoneRiverSteps = []
        editedRiver = EditedRiver(index: index, original: stroke)
        riverSeed = style.seed
        river = RiverSettings(brush: stroke.brush, style: style)
        riverSteps = [RiverStep(points: stroke.points, settings: river)]
        showRiver(through: stroke.points)

        let work = beginWork()
        Task {
            var others = strokes
            others.remove(at: index)
            let surroundings = await Self.stages(of: others).last ?? CGMutablePath()
            guard work == workCount else { return }
            editedRiver?.surroundings = surroundings
            endWork()
            showRiver(through: riverPoints)
        }
    }

    /// Follows points as they're set; `isFinal` once the finger lifts.
    private func setRiverPoints(_ points: [CGPoint], selected: Int?, isFinal: Bool) {
        var settings = river
        // A new point between two others splits the segment it's in.
        if points.count > riverPoints.count, let selected, selected > 0, selected < points.count - 1 {
            settings.style.splitSegment(selected - 1)
        }
        // A point only tapped is selected, with nothing to undo.
        if isFinal, points != riverPoints {
            river = settings
            riverSteps.append(RiverStep(points: points, settings: settings))
            undoneRiverSteps = []
        }
        selectRiverPoint(selected)
        showRiver(through: points, settings: settings)
    }

    private func selectRiverPoint(_ index: Int?) {
        selectedPoint = index
        canvas?.selectedWaypoint = index
    }

    private func showRiver(through points: [CGPoint], settings: RiverSettings? = nil) {
        guard let canvas else { return }
        canvas.waypoints = points
        guard points.count > 1 else {
            canvas.riverCourse = []
            return canvas.page.showLand(canvas.land)
        }
        let stroke = riverStroke(through: points, settings: settings ?? river)
        canvas.riverCourse = stroke.course
        // Until an edited river's surroundings are worked out the map shows it as it was.
        guard let land = editedRiver == nil ? canvas.land : editedRiver?.surroundings else { return }
        canvas.page.showLand(Landmass.applying(stroke, to: land))
    }

    private func riverStroke(through points: [CGPoint], settings: RiverSettings) -> LandStroke {
        var style = settings.style
        style.seed = riverSeed
        return LandStroke(river: style, brush: settings.brush, through: points)
    }

    /// Goes back or forward to how the river was after its latest step, if it has one.
    private func showLatestRiverStep() {
        if let step = riverSteps.last { river = step.settings }
        riverSettingsChanged = .distantPast
        selectRiverPoint(nil)
        selectSegment(selectedSegment)
        showRiver(through: riverPoints)
    }

    private nonisolated static func newRiverSeed() -> Int { Int.random(in: 0..<1_000_000) }

    // MARK: Changes

    /// Undoes the last change to a river under way, or the last change to the map.
    func undo() {
        // The first step of a river being edited is the river as it was.
        if editedRiver != nil, riverSteps.count == 1 { return cancelRiver() }
        if let step = riverSteps.popLast() {
            undoneRiverSteps.append(step)
            return showLatestRiverStep()
        }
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
        if let step = undoneRiverSteps.popLast() {
            riverSteps.append(step)
            return showLatestRiverStep()
        }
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
    /// The points set for a river under way.
    var waypoints: [CGPoint] = [] {
        didSet { showWaypoints() }
    }
    var selectedWaypoint: Int? {
        didSet { showWaypoints() }
    }
    /// Where the river under way really runs.
    var riverCourse: [RiverPlace] = [] {
        didSet { showSegment() }
    }
    /// The river's segment being changed. While there is one, touches pick segments and leave the
    /// river's points alone.
    var selectedSegment: Int? {
        didSet { showSegment() }
    }
    /// Called when a segment of the river under way is tapped.
    var onPickSegment: ((Int) -> Void)?
    /// Finds a finished river within reach of a place on the page.
    var riverAt: ((CGPoint, CGFloat) -> Int?)?
    /// Called when a finished river is tapped.
    var onPickRiver: ((Int) -> Void)?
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
    /// The finished river under a touch, picked up if the finger lifts.
    private var touchedRiver: Int?
    /// The segment nearest a touch, picked if the finger lifts.
    private var touchedSegment: Int?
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
    /// change; otherwise one of the river's points, or the river between them, which sets a new
    /// point there. Anywhere else sets a point at its end.
    private func touchRiver(at place: CGPoint) {
        if waypoints.isEmpty {
            touchedRiver = riverAt?(place, Self.riverReach / zoomScale)
            if touchedRiver != nil { return }
        }
        if selectedSegment != nil {
            touchedSegment = nearestPlace(to: place)?.segment
            return
        }
        waypointsBefore = waypoints
        func distance(_ point: CGPoint) -> CGFloat { hypot(point.x - place.x, point.y - place.y) * zoomScale }
        let nearest = waypoints.indices.min { distance(waypoints[$0]) < distance(waypoints[$1]) }
        if let nearest, distance(waypoints[nearest]) < Self.waypointReach {
            heldWaypoint = nearest
            isMovingWaypoint = false
            return
        }
        let stretch = nearestStretch(to: place)
        let onRiver = waypoints.count < 2 ? nil : nearestPlace(to: place).flatMap { distance($0.point) < Self.riverReach ? $0.segment + 1 : nil }
        let onPath = stretch.flatMap { $0.distance * zoomScale < Self.riverReach ? $0.end : nil }
        let index = onRiver ?? onPath ?? waypoints.count
        waypoints.insert(place, at: index)
        heldWaypoint = index
        isMovingWaypoint = true
    }

    private func nearestPlace(to place: CGPoint) -> RiverPlace? {
        func distance(_ point: CGPoint) -> CGFloat { hypot(point.x - place.x, point.y - place.y) }
        return riverCourse.min { distance($0.point) < distance($1.point) }
    }

    /// The straight stretch between two of the river's points nearest a place, by the point it ends at.
    private func nearestStretch(to place: CGPoint) -> (end: Int, distance: CGFloat)? {
        waypoints.indices.dropFirst().map { end in
            let (a, b) = (waypoints[end - 1], waypoints[end])
            let along = CGPoint(x: b.x - a.x, y: b.y - a.y)
            let part = ((place.x - a.x) * along.x + (place.y - a.y) * along.y) / max(along.x * along.x + along.y * along.y, 0.001)
            let t = min(max(part, 0), 1)
            return (end, hypot(a.x + along.x * t - place.x, a.y + along.y * t - place.y))
        }
        .min { $0.distance < $1.distance }
    }

    private func extendStroke(with touch: UITouch, event: UIEvent?) {
        guard touchedRiver == nil, touchedSegment == nil else { return }
        if let heldWaypoint {
            let place = touch.location(in: window)
            if hypot(place.x - strokeStart.x, place.y - strokeStart.y) > Self.dragDistance { isMovingWaypoint = true }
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
        if let river = touchedRiver {
            touchedRiver = nil
            if isKept { onPickRiver?(river) }
            return
        }
        if let segment = touchedSegment {
            touchedSegment = nil
            if isKept { onPickSegment?(segment) }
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
        guard !waypoints.isEmpty else { return }
        showWaypoints()
        showSegment()
    }

    private func showSegment() {
        page.showSegment(riverCourse.filter { $0.segment == selectedSegment }.map(\.point), zoom: zoomScale)
    }

    private func showWaypoints() {
        page.showWaypoints(waypoints, selected: selectedWaypoint, zoom: zoomScale)
    }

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
