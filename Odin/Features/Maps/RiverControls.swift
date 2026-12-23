import SwiftUI

/// Everything that can be set for a river: its width and the roughness of its banks, and its course.
struct RiverSettings: Equatable {
    var brush = LandBrush(width: 7, roughness: 0.4)
    var style = RiverStyle()
}

/// Shown over the foot of the map while the river tool is in use: what to do next, how the river
/// winds, and buttons to finish or drop it. The river's width and roughness are in the strip below.
struct RiverControls: View {
    let controller: MapCanvasController
    @Binding var style: RiverStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 20) {
                Text(hint)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                MapSlider(title: "Deviation", value: $style.deviation, range: 0...1)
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
        case 0: "Tap where the river starts, then points along its path."
        case 1: "Tap where it goes next."
        default: "Tap to add points, or drag one to move it."
        }
    }
}
