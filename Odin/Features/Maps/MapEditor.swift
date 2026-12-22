import SwiftUI

/// The map drawing screen: a canvas filling the screen under a bar saying what the map is of, with
/// the system drawing tools floating over it. Saves as you draw. Present it full screen, where no
/// back swipe competes with drawing.
///
/// The bar is a plain view, not a navigation bar: that watches the canvas scroll and can resize it
/// in response, which fits the page again, which scrolls it, without end.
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
        VStack(spacing: 0) {
            bar
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: [.horizontal, .bottom])
        }
        .odinBackground()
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

    private var bar: some View {
        HStack(spacing: 4) {
            barButton("Undo", systemImage: "arrow.uturn.backward", action: controller.undo)
                .disabled(!controller.canUndo)
            barButton("Redo", systemImage: "arrow.uturn.forward", action: controller.redo)
                .disabled(!controller.canRedo)
            subjectPicker
                .frame(maxWidth: .infinity)
            // As wide as the two buttons opposite, which keeps the menu centred.
            barButton("Done", systemImage: "checkmark") { dismiss() }
                .frame(width: 92, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { OdinHairline() }
    }

    private func barButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }
}
