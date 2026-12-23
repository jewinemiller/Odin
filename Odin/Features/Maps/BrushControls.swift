import SwiftUI

/// The strip under a map: whether dragging pans or draws, the tools, and the brush's settings. It stays
/// the same height in both modes, so switching never resizes the map.
struct BrushControls: View {
    @Binding var mode: MapMode
    @Binding var tool: MapTool
    @Binding var brush: LandBrush
    /// Whether a slider is being dragged.
    @Binding var isAdjusting: Bool

    var body: some View {
        // One row where there's room for it, otherwise the sliders go beneath the tools.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { tools; sliders }
            VStack(alignment: .leading, spacing: 8) { tools; sliders }
        }
        .frame(maxWidth: 640)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { OdinHairline() }
    }

    private var tools: some View {
        HStack(spacing: 12) {
            Picker("Mode", selection: $mode) {
                ForEach(MapMode.allCases, id: \.self) { mode in
                    Image(systemName: mode.systemImage)
                        .accessibilityLabel(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 92)
            ForEach(MapTool.allCases, id: \.self, content: toolButton)
        }
    }

    private var sliders: some View {
        HStack(spacing: 16) {
            slider("Brush Size", value: $brush.width, in: LandBrush.widths)
            slider("Roughness", value: $brush.roughness, in: 0...1)
        }
        .disabled(mode == .pan)
        .opacity(mode == .pan ? 0.4 : 1)
    }

    /// Picking a tool also starts drawing with it.
    private func toolButton(_ choice: MapTool) -> some View {
        Button {
            tool = choice
            mode = .draw
        } label: {
            MapToolIcon(tool: choice, isSelected: tool == choice)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.rawValue)
        .accessibilityAddTraits(tool == choice ? .isSelected : [])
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
        .frame(minWidth: 130, idealWidth: 130)
    }
}

/// A tool as a small tile of map, ringed when it's the one in use.
private struct MapToolIcon: View {
    let tool: MapTool
    let isSelected: Bool

    private static let shape = RoundedRectangle(cornerRadius: 8)

    var body: some View {
        picture
            .frame(width: 40, height: 40)
            .background(tool == .land ? Color.odinOcean : Color.odinLand)
            .clipShape(Self.shape)
            .overlay {
                Self.shape.strokeBorder(isSelected ? Color.odinForest : Color.odinInkGhost, lineWidth: isSelected ? 2.5 : 1)
            }
            .contentShape(.rect)
    }

    @ViewBuilder
    private var picture: some View {
        switch tool {
        case .land:
            LandDab(brush: LandBrush(width: 24, roughness: 0.7), zoom: 1)
        case .eraser:
            Image(systemName: "eraser")
                .font(.title3)
                .foregroundStyle(Color.odinInk)
        }
    }
}

/// The brush's mark at its size on the map, shown over it while the brush is being changed.
struct BrushPreview: View {
    let tool: MapTool
    let brush: LandBrush
    let zoom: CGFloat

    var body: some View {
        LandDab(brush: brush, zoom: zoom, color: tool == .eraser ? .odinOcean : .odinLand)
            .shadow(color: .odinInk.opacity(0.35), radius: 8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A dab of land as the brush draws it, or of sea as the eraser does.
private struct LandDab: View {
    let brush: LandBrush
    let zoom: CGFloat
    var color = Color.odinLand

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
            context.fill(land, with: .color(color))
        }
    }
}

/// The setting for how many ripple lines follow the map's coasts.
struct RippleControls: View {
    let controller: MapCanvasController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Coast Ripples")
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Spacer()
                Text(amount)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            Slider(value: count, in: 0...Double(CoastRipples.distances.count), step: 1) { Text("Coast Ripples") }
        }
        .padding(16)
        .frame(width: 260)
    }

    private var amount: String {
        switch controller.rippleCount {
        case 0: "Off"
        case 1: "1 line"
        case let count: "\(count) lines"
        }
    }

    private var count: Binding<Double> {
        Binding { Double(controller.rippleCount) } set: { controller.setRippleCount(Int($0)) }
    }
}
