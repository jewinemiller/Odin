import SwiftUI

/// The map drawing screen: a canvas filling the screen under a bar saying what the map is of, with
/// the system drawing tools floating over it. Saves as you draw. Present it full screen, where no
/// back swipe competes with drawing.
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
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: [.horizontal, .bottom])
                .odinBackground()
                .navigationTitle("Map")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .defersSystemGestures(on: .all)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.save() }
        }
        .onDisappear { controller.finish() }
    }

    @ViewBuilder
    private var canvas: some View {
        if controller.openedDrawing != nil {
            MapCanvas(controller: controller)
                .accessibilityLabel("Map of \(map.title)")
        } else {
            Text("This map can't be opened. It may have been drawn with a newer version of iOS.")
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

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button("Undo", systemImage: "arrow.uturn.backward", action: controller.undo)
                .disabled(!controller.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward", action: controller.redo)
                .disabled(!controller.canRedo)
        }
        ToolbarItem(placement: .principal) { subjectPicker }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Done", systemImage: "checkmark") { dismiss() }
        }
    }
}
