import PencilKit
import SwiftUI

/// The sheet every map is drawn on.
enum MapPage {
    /// Square, so it fits a phone and an unfolded one alike. Strokes are stored in these points.
    static let size = CGSize(width: 800, height: 800)

    /// The drawing in `data` (blank when nil), or nil when the data can't be read.
    static func drawing(from data: Data?) -> PKDrawing? {
        guard let data else { return PKDrawing() }
        return try? PKDrawing(data: data)
    }
}

/// Connects a map to the canvas it's drawn on: loads its drawing, saves changes shortly after each
/// stroke, and tells the editor what can be undone and how much room the tools take up.
@MainActor
@Observable
final class MapCanvasController: NSObject, PKCanvasViewDelegate, PKToolPickerObserver {
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// Height the tools cover at the bottom of the screen; 0 while they float.
    private(set) var toolsHeight: CGFloat = 0

    /// The map's drawing as it was opened; nil when it can't be read, and then it is left untouched.
    @ObservationIgnored private(set) lazy var openedDrawing = MapPage.drawing(from: map.drawingData)

    @ObservationIgnored private let map: WorldMap
    /// Kept until the editor is gone, so the last strokes can be saved as it closes.
    @ObservationIgnored private var canvas: MapCanvasView?
    @ObservationIgnored private var savedDrawing = PKDrawing()
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    init(map: WorldMap) {
        self.map = map
    }

    func attach(_ canvas: MapCanvasView) {
        guard let drawing = openedDrawing else { return }
        self.canvas = canvas
        savedDrawing = drawing
        canvas.drawing = drawing
        canvas.delegate = self
        canvas.toolPicker.addObserver(self)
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

    private func saveSoon() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    // MARK: Canvas

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        saveSoon()
        // The change may be registered for undo only after this call.
        Task { refreshUndo() }
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        // The tools hide if something else took focus; drawing brings them back.
        if !canvasView.isFirstResponder { canvasView.becomeFirstResponder() }
    }

    private func refreshUndo() {
        canUndo = canvas?.undoManager?.canUndo ?? false
        canRedo = canvas?.undoManager?.canRedo ?? false
    }

    // MARK: Tools

    func toolPickerFramesObscuredDidChange(_ toolPicker: PKToolPicker) { measureTools(toolPicker) }
    func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) { measureTools(toolPicker) }

    private func measureTools(_ toolPicker: PKToolPicker) {
        guard let window = canvas?.window else { return }
        let frame = toolPicker.frameObscured(in: window)
        let covered = frame.isNull || frame.isEmpty ? 0 : window.bounds.maxY - frame.minY - window.safeAreaInsets.bottom
        toolsHeight = max(covered, 0)
    }
}

/// The PencilKit canvas in SwiftUI. Give it a square frame (see `MapPage.size`).
struct MapCanvas: UIViewRepresentable {
    let controller: MapCanvasController

    func makeUIView(context: Context) -> MapCanvasView {
        let canvas = MapCanvasView()
        controller.attach(canvas)
        return canvas
    }

    func updateUIView(_ canvas: MapCanvasView, context: Context) {}
}

/// A canvas drawn on with Apple Pencil or a finger; two fingers pan and zoom. Zoomed all the way
/// out it shows exactly the whole page.
final class MapCanvasView: PKCanvasView {
    let toolPicker = PKToolPicker()

    private static let closestZoom: CGFloat = 8
    /// Its own, so undo here never reaches edits made elsewhere in the app.
    private let drawingUndoManager = UndoManager()
    private var fittedWidth: CGFloat = 0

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
        if bounds.width > 0, bounds.width != fittedWidth { fitPage() }
    }

    /// Fits the page to a new width (first shown, folded, unfolded, turned), keeping how far in
    /// the user had zoomed and where they were looking.
    private func fitPage() {
        let fit = bounds.width / MapPage.size.width
        let closeness = fittedWidth > 0 ? zoomScale / minimumZoomScale : 1
        let corner = CGPoint(x: contentOffset.x / zoomScale, y: contentOffset.y / zoomScale)
        let isFirst = fittedWidth == 0
        fittedWidth = bounds.width
        minimumZoomScale = fit
        maximumZoomScale = fit * Self.closestZoom
        zoomScale = fit * closeness
        contentSize = CGSize(width: MapPage.size.width * zoomScale, height: MapPage.size.height * zoomScale)
        contentOffset = isFirst ? .zero : CGPoint(
            x: min(max(corner.x * zoomScale, 0), contentSize.width - bounds.width),
            y: min(max(corner.y * zoomScale, 0), max(contentSize.height - bounds.height, 0))
        )
    }
}
