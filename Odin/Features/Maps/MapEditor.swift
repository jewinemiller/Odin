import SwiftUI

/// The map drawing screen: the map between a bar saying what it's of and the brush controls. Saves
/// as you draw. Present it full screen, where no back swipe competes with drawing.
///
/// The bar is a plain view, not a navigation bar: that watches the canvas scroll and can resize it
/// in response, which fits the page again, which scrolls it, without end.
struct MapEditor: View {
    @Bindable private var controller: MapCanvasController
    @Bindable private var map: WorldMap

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var mode: MapMode
    @State private var tool = MapTool.land
    @State private var showsRipples = false
    @State private var isAdjustingBrush = false
    @State private var showsPreview = false
    @State private var previewEnd: Task<Void, Never>?
    // Kept from one map to the next.
    @AppStorage("landBrushWidth") private var brushWidth = LandBrush().width
    @AppStorage("landBrushRoughness") private var brushRoughness = LandBrush().roughness
    @AppStorage("islandBrushWidth") private var paintBrushWidth = 3.0
    @AppStorage("islandBrushRoughness") private var paintBrushRoughness = LandBrush().roughness
    @State private var paintTool = RiverPaintTool.land
    @State private var riverControlsHeight: CGFloat = 0

    /// A blank map opens ready to draw, any other ready to look around.
    init(controller: MapCanvasController) {
        self.controller = controller
        map = controller.map
        _mode = State(initialValue: controller.isBlank ? .draw : .pan)
    }

    private var isPainting: Bool { tool == .river && controller.river.isPainting }

    /// Drawing on a river has a brush of its own.
    private var brush: Binding<LandBrush> {
        let width = isPainting ? $paintBrushWidth : $brushWidth
        let roughness = isPainting ? $paintBrushRoughness : $brushRoughness
        return Binding {
            LandBrush(width: width.wrappedValue, roughness: roughness.wrappedValue)
        } set: {
            width.wrappedValue = $0.width
            roughness.wrappedValue = $0.roughness
        }
    }

    /// The tool whose brush is previewed; none for a river's course.
    private var previewedTool: MapTool? {
        guard tool == .river else { return tool }
        guard isPainting, paintTool != .waterfall else { return nil }
        return [.eraser, .lake, .oxbow].contains(paintTool) ? .eraser : .land
    }

    private var showsRiverControls: Bool { tool == .river && mode == .draw }

    var body: some View {
        VStack(spacing: 0) {
            bar
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: .horizontal)
            BrushControls(controller: controller, mode: $mode, tool: $tool, brush: brush, paintTool: $paintTool, river: $controller.riverSettings, isAdjusting: $isAdjustingBrush)
        }
        .odinBackground()
        .defersSystemGestures(on: .all)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.save() }
        }
        .onChange(of: brush.wrappedValue, showPreview)
        .onChange(of: isAdjustingBrush, showPreview)
        .onChange(of: isPainting) { paintTool = .land }
        // Picking another tool keeps the river under way.
        .onChange(of: tool) { controller.finishRiver() }
        .onDisappear { controller.finish() }
    }

    /// Shows what the brush draws until a moment after it last changed. A slider can say it has been
    /// let go while it's still being dragged, so that alone never hides the preview.
    private func showPreview() {
        previewEnd?.cancel()
        showsPreview = true
        guard !isAdjustingBrush else { return }
        previewEnd = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { showsPreview = false }
        }
    }

    @ViewBuilder
    private var canvas: some View {
        if controller.strokes != nil {
            MapCanvas(controller: controller, mode: mode, tool: tool, brush: brush.wrappedValue, paintTool: paintTool, roomBelow: showsRiverControls ? riverControlsHeight : 0)
                .accessibilityLabel("Map of \(map.title)")
                .overlay {
                    if showsPreview, mode == .draw, let previewedTool { BrushPreview(tool: previewedTool, brush: brush.wrappedValue, zoom: controller.zoom) }
                }
                .clipped()
                .overlay(alignment: .bottom) {
                    if showsRiverControls {
                        RiverControls(controller: controller, style: $controller.riverSettings.style, paintTool: $paintTool)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { riverControlsHeight = $0 }
                    }
                }
        } else {
            Text("This map can't be opened. It may have been drawn with a newer version of Odin.")
                .font(.odinBody)
                .foregroundStyle(Color.odinInkFaded)
                .multilineTextAlignment(.center)
                .padding(OdinMetrics.screenPadding)
        }
    }

    /// What the map is of: the whole world, or one of its locations.
    private var subjectPicker: some View {
        Picker("Map of", selection: $map.location) {
            Text("Whole world").tag(Entity?.none)
            ForEach(map.world?.entities(of: .location) ?? []) { location in
                Text(location.nameAndDescriptor).tag(Optional(location))
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
    }

    private var bar: some View {
        HStack(spacing: 4) {
            MapButton(title: "Coast Ripples", systemImage: "water.waves") { showsRipples = true }
                .popover(isPresented: $showsRipples) {
                    RippleControls(controller: controller)
                        .presentationCompactAdaptation(.popover)
                }
            subjectPicker
                .frame(maxWidth: .infinity)
            MapButton(title: "Done", systemImage: "checkmark") { dismiss() }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { OdinHairline() }
    }
}
