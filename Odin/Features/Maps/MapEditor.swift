import SwiftUI

/// The map drawing screen: what the map is of, the canvas, and the system drawing tools. Saves as
/// you draw. Present it full screen, where no back swipe competes with drawing.
struct MapEditor: View {
    @Bindable var map: WorldMap

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller: MapCanvasController

    init(map: WorldMap) {
        self.map = map
        _controller = State(initialValue: MapCanvasController(map: map))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                subjectPicker
                canvas
                Spacer(minLength: 0)
            }
            .padding(12)
            .padding(.bottom, controller.toolsHeight)
            .frame(maxWidth: .infinity)
            .odinBackground()
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.save() }
        }
        .onDisappear { controller.finish() }
    }

    @ViewBuilder
    private var canvas: some View {
        if controller.openedDrawing != nil {
            MapCanvas(controller: controller)
                .aspectRatio(MapPage.size, contentMode: .fit)
                .mapPlateFrame()
                .accessibilityLabel("Map of \(map.title)")
        } else {
            Text("This map can't be opened. It may have been drawn with a newer version of iOS.")
                .font(.odinBody)
                .foregroundStyle(Color.odinInkFaded)
                .multilineTextAlignment(.center)
                .padding(OdinMetrics.screenPadding)
        }
    }

    /// The whole world, or one of its locations.
    private var subjectPicker: some View {
        HStack(spacing: 4) {
            Text("Map of")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
            Picker("Map of", selection: $map.location) {
                Text("The whole world").tag(Entity?.none)
                ForEach(map.world?.entities(of: .location) ?? []) { location in
                    Text(location.nameAndDescriptor).tag(Optional(location))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button("Undo", systemImage: "arrow.uturn.backward", action: controller.undo)
                .disabled(!controller.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward", action: controller.redo)
                .disabled(!controller.canRedo)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Done", systemImage: "checkmark") { dismiss() }
        }
    }
}
