import SwiftUI

/// The strip under a map: whether dragging pans or draws, the tools, the settings of the one in use,
/// and undo and redo. It stays the same height whatever is in use, so switching never resizes the map.
struct BrushControls: View {
    let controller: MapCanvasController
    @Binding var mode: MapMode
    @Binding var tool: MapTool
    /// The brush of the land brush and the eraser, or the one for drawing on a river.
    @Binding var brush: LandBrush
    /// What draws on a river. The river stays the tool in use, and the land brush and the eraser are
    /// two of these.
    @Binding var paintTool: RiverPaintTool
    /// The settings of the river tool. Those of a river's course are in `RiverControls`.
    @Binding var river: RiverSettings
    /// Whether one of the brush's sliders is being dragged.
    @Binding var isAdjusting: Bool

    var body: some View {
        // One row where there's room for it, otherwise the sliders go above the tools.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { tools; sliders; history }
            VStack(alignment: .leading, spacing: 8) {
                sliders
                HStack(spacing: 8) { tools; Spacer(minLength: 0); history }
            }
        }
        .frame(maxWidth: 720)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { OdinHairline() }
    }

    private var tools: some View {
        HStack(spacing: 8) {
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

    private var history: some View {
        HStack(spacing: 0) {
            MapButton(title: "Undo", systemImage: "arrow.uturn.backward", action: controller.undo)
                .disabled(!controller.canUndo)
            MapButton(title: "Redo", systemImage: "arrow.uturn.forward", action: controller.redo)
                .disabled(!controller.canRedo)
        }
    }

    private var isPainting: Bool { tool == .river && controller.river.isPainting }

    /// Which of the strip's tools shows as the one in use, if any does.
    private func isShown(_ choice: MapTool) -> Bool {
        guard isPainting else { return tool == choice }
        return choice == .land && paintTool == .land || choice == .eraser && paintTool == .eraser
    }

    private var riverWidthTitle: String {
        if controller.river.segment != nil { return "Segment Width" }
        return controller.river.isBranch ? "Branch Width" : "River Width"
    }

    private var sliders: some View {
        let isCourse = tool == .river && !isPainting
        return HStack(spacing: isCourse ? 12 : 16) {
            if isCourse {
                MapSlider(title: riverWidthTitle, value: $river.brush.width, range: RiverStyle.widths, minWidth: 90)
                MapSlider(title: "Width Variation", value: $river.style.widthVariation, range: 0...1, minWidth: 90)
                MapSlider(title: "Bank Roughness", value: $river.brush.roughness, range: 0...1, minWidth: 90)
            } else {
                MapSlider(title: "Brush Size", value: $brush.width, range: isPainting ? RiverPaint.brushWidths : LandBrush.widths, isFinerWhenSmall: true) { isAdjusting = $0 }
                MapSlider(title: "Roughness", value: $brush.roughness, range: 0...1) { isAdjusting = $0 }
            }
        }
        .disabled(isIdle)
        .opacity(isIdle ? 0.4 : 1)
    }

    /// Whether the sliders make no difference to what's in use.
    private var isIdle: Bool { mode == .pan || isPainting && paintTool == .waterfall }

    /// Picking a tool also starts drawing with it. While drawing on a river the land brush and the
    /// eraser are for that, and the river goes back to its course.
    private func pick(_ choice: MapTool) {
        mode = .draw
        guard isPainting else { return tool = choice }
        paintTool = choice == .eraser ? .eraser : .land
        if choice == .river { controller.changeRiver { $0.setPainting(false) } }
    }

    private func toolButton(_ choice: MapTool) -> some View {
        Button {
            pick(choice)
        } label: {
            MapToolIcon(tool: choice, isSelected: isShown(choice))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.rawValue)
        .accessibilityAddTraits(isShown(choice) ? .isSelected : [])
    }
}

/// A slider with its name above it, for the settings around a map.
struct MapSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var minWidth: CGFloat = 130
    /// Whether more of the slider is given to its small values, for a wide range.
    var isFinerWhenSmall = false
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(1)
                .accessibilityHidden(true)
            Slider(value: position, in: 0...1) { Text(title) } onEditingChanged: { onEditingChanged($0) }
        }
        .frame(minWidth: minWidth, idealWidth: minWidth)
    }

    private var position: Binding<Double> {
        let power: Double = isFinerWhenSmall ? 3 : 1
        let size = range.upperBound - range.lowerBound
        return Binding {
            pow(min(max((value - range.lowerBound) / size, 0), 1), 1 / power)
        } set: {
            value = range.lowerBound + size * pow($0, power)
        }
    }
}

extension View {
    /// Makes a small tile of map for a tool, ringed when it's the one in use.
    func mapToolTile(_ background: Color, isSelected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return frame(width: 40, height: 40)
            .background(background)
            .clipShape(shape)
            .overlay { shape.strokeBorder(isSelected ? Color.odinForest : Color.odinInkGhost, lineWidth: isSelected ? 2.5 : 1) }
            .contentShape(.rect)
    }
}

/// A tool as a small tile of map.
private struct MapToolIcon: View {
    let tool: MapTool
    let isSelected: Bool

    var body: some View {
        picture.mapToolTile(tool == .land ? .odinOcean : .odinLand, isSelected: isSelected)
    }

    @ViewBuilder
    private var picture: some View {
        switch tool {
        case .land:
            LandDab(brush: LandBrush(width: 24, roughness: 0.7), zoom: 1)
        case .eraser:
            symbol("eraser")
        case .river:
            symbol("point.topleft.down.to.point.bottomright.curvepath")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.title3)
            .foregroundStyle(Color.odinInk)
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

/// An icon button in the bars around a map.
struct MapButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }
}

/// The settings for the ripple lines off the map's coasts.
struct RippleControls: View {
    let controller: MapCanvasController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Coast Ripples")
                .font(.odinHeadline)
                .foregroundStyle(Color.odinInk)
            slider("Lines", amount: style.count == 0 ? "Off" : "\(style.count)") {
                Slider(value: count, in: 0...Double(CoastRipples.distances.count), step: 1) { Text("Lines") }
            }
            Group {
                slider("Vertical Distance", amount: style.spread.formatted(.number.precision(.fractionLength(1))) + "×") {
                    Slider(value: value(\.spread), in: RippleStyle.spreads) { Text("Vertical Distance") }
                }
                slider("Horizontal Distance", amount: style.gap < 1 ? "Unbroken" : "\(Int(style.gap))") {
                    Slider(value: value(\.gap), in: RippleStyle.gaps) { Text("Horizontal Distance") }
                }
            }
            .disabled(style.count == 0)
            .opacity(style.count == 0 ? 0.4 : 1)
        }
        .padding(16)
        .frame(width: 280)
    }

    private var style: RippleStyle { controller.ripples }

    private func slider(_ title: String, amount: String, @ViewBuilder slider: () -> some View) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(amount)
                    .monospacedDigit()
            }
            .font(.odinCaption)
            .foregroundStyle(Color.odinInkFaded)
            .accessibilityHidden(true)
            slider()
        }
    }

    private var count: Binding<Double> {
        Binding { Double(style.count) } set: { value(\.count).wrappedValue = Int($0) }
    }

    private func value<Value>(_ part: WritableKeyPath<RippleStyle, Value>) -> Binding<Value> {
        Binding {
            style[keyPath: part]
        } set: {
            var changed = style
            changed[keyPath: part] = $0
            controller.setRipples(changed)
        }
    }
}
