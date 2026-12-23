import SwiftUI

/// The strip under a map: whether dragging pans or draws, and the land brush's settings. It stays
/// the same height in both modes, so switching never resizes the map.
struct BrushControls: View {
    @Binding var mode: MapMode
    @Binding var brush: LandBrush
    /// Whether a slider is being dragged.
    @Binding var isAdjusting: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            Picker("Mode", selection: $mode) {
                ForEach(MapMode.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 124)
            Group {
                slider("Brush Size", value: $brush.width, in: LandBrush.widths)
                slider("Roughness", value: $brush.roughness, in: 0...1)
            }
            .disabled(mode == .pan)
            .opacity(mode == .pan ? 0.4 : 1)
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { OdinHairline() }
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(1)
                .accessibilityHidden(true)
            Slider(value: value, in: range) { Text(title) } onEditingChanged: { isAdjusting = $0 }
        }
    }
}

/// A dab of land as the brush would draw it, at its size on the map.
struct BrushPreview: View {
    let brush: LandBrush
    let zoom: CGFloat

    var body: some View {
        Canvas { context, size in
            var dab = LandStroke(brush: brush)
            let centre = CGPoint(x: MapPage.size.width / 2, y: MapPage.size.height / 2)
            dab.add(centre)
            let land = Path(Coastline.outline(of: dab))
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: zoom, y: zoom)
            context.translateBy(x: -centre.x, y: -centre.y)
            context.stroke(land, with: .color(.odinInk), style: StrokeStyle(lineWidth: MapPage.coastWidth, lineJoin: .round))
            context.fill(land, with: .color(.odinLand))
        }
        .shadow(color: .odinInk.opacity(0.35), radius: 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
