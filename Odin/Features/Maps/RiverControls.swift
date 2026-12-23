import SwiftUI

/// Everything that can be set for a river: its width and the roughness of its banks, and its course.
struct RiverSettings: Codable, Equatable {
    var brush = LandBrush(width: 7, roughness: 0.4)
    var style = RiverStyle()

    private static let key = "riverSettings"

    /// Those last used for a new river, kept from one map to the next.
    static var saved: RiverSettings {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return RiverSettings() }
            return (try? JSONDecoder().decode(RiverSettings.self, from: data)) ?? RiverSettings()
        }
        set {
            var kept = newValue
            // Which way it flows is one river's own.
            kept.style.isReversed = false
            UserDefaults.standard.set(try? JSONEncoder().encode(kept), forKey: key)
        }
    }
}

/// Shown over the foot of the map while the river tool is in use: what to do next, how the river
/// winds and widens, and buttons to remove the selected point, finish the river, drop the
/// changes, or delete a river being edited. The river's width and roughness are in the strip below.
struct RiverControls: View {
    let controller: MapCanvasController
    @Binding var style: RiverStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(hint)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Remove Point", systemImage: "minus.circle", action: controller.removeSelectedPoint)
                    .labelStyle(.iconOnly)
                    .disabled(!controller.canRemovePoint)
                if controller.isEditingRiver {
                    Button("Delete River", systemImage: "trash", role: .destructive, action: controller.deleteRiver)
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color.odinEmber)
                }
                Button("Cancel", action: controller.cancelRiver)
                    .disabled(pointCount == 0)
                Button("Finish", action: controller.finishRiver)
                    .bold()
                    .disabled(pointCount < 2)
            }
            .font(.odinHeadline)
            .frame(minHeight: 36)
            HStack(spacing: 16) {
                MapSlider(title: "Meander", value: $style.meander, range: 0...1)
                MapSlider(title: "Widening", value: $style.widening, range: 0...1)
                Button("Reverse Flow", systemImage: "arrow.left.arrow.right") { style.isReversed.toggle() }
                    .labelStyle(.iconOnly)
                    .font(.odinHeadline)
                    .frame(minWidth: 36, minHeight: 44)
                    .contentShape(.rect)
                    .disabled(style.widening == 0 || pointCount < 2)
            }
        }
        .frame(maxWidth: 720)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.odinParchment)
        .overlay(alignment: .top) { OdinHairline() }
    }

    private var pointCount: Int { controller.riverPoints.count }

    private var hint: String {
        switch pointCount {
        case 0: "Tap where a new river starts, or tap a river to change it."
        case 1: "Tap where it goes next."
        default: "Drag points or the river to reshape it. Tap a point to select it."
        }
    }
}
