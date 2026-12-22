import PencilKit
import SwiftUI

/// The sheet every map is drawn on.
enum MapPage {
    /// Square, so it suits a folded and an unfolded phone alike. Strokes are stored in these
    /// points, so changing it would shift every saved map.
    static let size = CGSize(width: 800, height: 800)

    /// The drawing in `data` (blank when nil), or nil when the data can't be read.
    static func drawing(from data: Data?) -> PKDrawing? {
        guard let data else { return PKDrawing() }
        return try? PKDrawing(data: data)
    }
}

/// Connects a map to the canvas it's drawn on: loads its drawing, saves changes once drawing
/// pauses, and tells the editor what can be undone.
@MainActor
@Observable
final class MapCanvasController: NSObject, PKCanvasViewDelegate, PKToolPickerObserver {
    private(set) var canUndo = false
    private(set) var canRedo = false

    /// The map's drawing as it was opened; nil when it can't be read, and then it is left untouched.
    @ObservationIgnored private(set) lazy var openedDrawing = MapPage.drawing(from: map.drawingData)

    @ObservationIgnored private let map: WorldMap
    /// Set once the opened drawing is on it, so a canvas still empty is never saved over the map.
    /// Kept until the editor is gone, so the last strokes can be saved as it closes.
    @ObservationIgnored private var canvas: MapCanvasView?
    @ObservationIgnored private var savedDrawing = PKDrawing()
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var isDrawing = false

    init(map: WorldMap) {
        self.map = map
    }

    /// Puts the map's drawing on a canvas that has been laid out.
    func load(into canvas: MapCanvasView) {
        guard let drawing = openedDrawing else { return }
        canvas.drawing = drawing
        savedDrawing = canvas.drawing
        self.canvas = canvas
        canvas.delegate = self
        canvas.toolPicker.addObserver(self)
        makeRoomForTools(canvas.toolPicker)
    }

    func undo() { canvas?.undoManager?.undo() }
    func redo() { canvas?.undoManager?.redo() }

    // MARK: Saving

    /// Saves the drawing now if it has changed.
    func save() {
        pendingSave?.cancel()
        guard let canvas, !map.isDeleted, canvas.drawing != savedDrawing else { return }
        savedDrawing = canvas.drawing
        map.drawingData = savedDrawing.dataRepresentation()
        map.updatedAt = Date()
        try? map.modelContext?.save()
    }

    /// Saves when the editor closes. A map that was never drawn on is discarded.
    func finish() {
        save()
        guard canvas != nil, !map.isDeleted, map.drawingData == nil else { return }
        map.modelContext?.delete(map)
    }

    /// Saves a second after the last change, and never in the middle of a stroke.
    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, !self.isDrawing else { return }
            self.save()
        }
    }

    // MARK: Canvas

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        saveSoon()
        // The change may be registered for undo only after this call.
        Task { refreshUndo() }
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        isDrawing = true
        // The tools hide if something else took focus; drawing brings them back.
        if !canvasView.isFirstResponder { canvasView.becomeFirstResponder() }
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        isDrawing = false
        saveSoon()
    }

    private func refreshUndo() {
        canUndo = canvas?.undoManager?.canUndo ?? false
        canRedo = canvas?.undoManager?.canRedo ?? false
    }

    // MARK: Tools

    func toolPickerFramesObscuredDidChange(_ toolPicker: PKToolPicker) { makeRoomForTools(toolPicker) }
    func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) { makeRoomForTools(toolPicker) }

    /// Lets the page scroll clear of tools docked at the bottom. Only the scrolling margin changes,
    /// never the canvas's size, and it only grows, so tools moving about don't disturb the drawing.
    private func makeRoomForTools(_ toolPicker: PKToolPicker) {
        guard let canvas, let window = canvas.window else { return }
        let tools = toolPicker.frameObscured(in: window)
        guard !tools.isNull, !tools.isEmpty else { return }
        let covered = canvas.convert(canvas.bounds, to: window).maxY - tools.minY
        if covered > canvas.contentInset.bottom { canvas.contentInset.bottom = covered }
    }
}

/// The PencilKit canvas in SwiftUI. Give it all the space there is; the tools float over it.
struct MapCanvas: UIViewRepresentable {
    let controller: MapCanvasController

    func makeUIView(context: Context) -> MapCanvasView {
        let canvas = MapCanvasView()
        canvas.onReady = { [weak controller, weak canvas] in
            if let canvas { controller?.load(into: canvas) }
        }
        return canvas
    }

    func updateUIView(_ canvas: MapCanvasView, context: Context) {}
}

/// A canvas drawn on with Apple Pencil or a finger; two fingers pan and zoom. The page always
/// covers the whole view, so everywhere that shows can be drawn on.
final class MapCanvasView: PKCanvasView {
    let toolPicker = PKToolPicker()
    /// Called once, when the page has been sized and a drawing can be put on it.
    var onReady: (() -> Void)?

    private static let closestZoom: CGFloat = 8
    /// Its own, so undo here never reaches edits made elsewhere in the app.
    private let drawingUndoManager = UndoManager()
    private var fittedSize = CGSize.zero

    override var undoManager: UndoManager? { drawingUndoManager }

    override init(frame: CGRect) {
        super.init(frame: frame)
        drawingPolicy = .anyInput
        overrideUserInterfaceStyle = .light
        backgroundColor = UIColor(Color.odinVellum)
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        toolPicker.colorUserInterfaceStyle = .light
        toolPicker.overrideUserInterfaceStyle = .light
        toolPicker.showsDrawingPolicyControls = false
        toolPicker.addObserver(self)
        toolPicker.setVisible(true, forFirstResponder: self)
    }

    required init?(coder: NSCoder) {
        fatalError("MapCanvasView is made in code")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // Focus, which shows the tools, is refused until the view has settled in its window.
        Task { becomeFirstResponder() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, bounds.size != fittedSize else { return }
        fitPage()
        onReady?()
        onReady = nil
    }

    /// Fits the page to a new view size (first shown, folded, unfolded, turned), keeping how far in
    /// the user had zoomed and the middle of what they were looking at.
    private func fitPage() {
        let page = MapPage.size
        let isFirst = fittedSize == .zero
        let closeness = isFirst ? 1 : zoomScale / minimumZoomScale
        let middle = isFirst ? CGPoint(x: page.width / 2, y: page.height / 2) : CGPoint(
            x: (contentOffset.x + fittedSize.width / 2) / zoomScale,
            y: (contentOffset.y + fittedSize.height / 2) / zoomScale
        )
        fittedSize = bounds.size

        // PencilKit takes the page's size from `contentSize` at a zoom of 1. Sized while zoomed, it
        // gets the page wrong and cuts the drawing off, so size first and zoom after.
        let cover = max(bounds.width / page.width, bounds.height / page.height)
        minimumZoomScale = min(cover, 1)
        maximumZoomScale = max(cover * Self.closestZoom, 1)
        zoomScale = 1
        contentSize = page
        zoomScale = cover * closeness
        minimumZoomScale = cover
        maximumZoomScale = cover * Self.closestZoom

        contentOffset = CGPoint(
            x: min(max(middle.x * zoomScale - bounds.width / 2, 0), max(contentSize.width - bounds.width, 0)),
            y: min(max(middle.y * zoomScale - bounds.height / 2, 0), max(contentSize.height - bounds.height, 0))
        )
    }
}
