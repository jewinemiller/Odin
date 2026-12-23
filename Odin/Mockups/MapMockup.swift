import SwiftUI

/// Map drawing: canvas in the middle, tools at hand, layers and selection to the side.
struct MapMockup: View {
    @State private var tool: MockMapTool = .settlement
    @State private var brushSize: Double = 0.4

    var body: some View {
        AdaptiveLayout { layout in
            switch layout {
            case .compact: compact
            case .regular: regular
            case .wide: wide
            }
        }
        .odinBackground()
        .navigationTitle("Map of Eldmere")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Undo", systemImage: "arrow.uturn.backward") {}
                Button("Redo", systemImage: "arrow.uturn.forward") {}
                Button("Layers", systemImage: "square.3.layers.3d") {}
            }
        }
    }

    // Phone: the map fills the screen; tools float in a tray along the bottom.
    private var compact: some View {
        canvas(focus: CGPoint(x: 540, y: 430), zoom: 0.9)
            .padding(12)
            .overlay(alignment: .bottom) {
                ToolTray(selection: $tool, axis: .horizontal)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
            }
    }

    // Unfolded portrait: a tool rail on the left, brush settings along the bottom.
    private var regular: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                ToolTray(selection: $tool, axis: .vertical)
                canvas()
            }
            BrushPanel(tool: tool, brushSize: $brushSize, isCompact: true)
        }
        .padding(16)
    }

    // Unfolded landscape: rail, canvas, and an inspector for layers and the selection.
    private var wide: some View {
        HStack(alignment: .top, spacing: 14) {
            ToolTray(selection: $tool, axis: .vertical)
            canvas()
            ScrollView {
                VStack(spacing: 14) {
                    SelectionPanel()
                    LayersPanel()
                    BrushPanel(tool: tool, brushSize: $brushSize, isCompact: false)
                }
            }
            .frame(width: 250)
        }
        .padding(16)
    }

    private func canvas(focus: CGPoint? = nil, zoom: CGFloat = 1) -> some View {
        MapArtwork(focus: focus, zoom: zoom, selected: "Haldor's Reach")
            .overlay(alignment: .topTrailing) { CompassRose(size: 58).padding(18) }
            .overlay(alignment: .topLeading) { MapScaleBar().padding(18) }
            .mapPlateFrame()
            .shadow(color: Color.odinInk.opacity(0.1), radius: 8, y: 3)
    }
}

// MARK: - Tools

enum MockMapTool: String, CaseIterable, Identifiable {
    case pen, brush, mountain, forest, settlement, road, label, eraser

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: "Coast"
        case .brush: "Terrain"
        case .mountain: "Mountains"
        case .forest: "Forest"
        case .settlement: "Settlement"
        case .road: "Road"
        case .label: "Label"
        case .eraser: "Erase"
        }
    }

    var systemImage: String {
        switch self {
        case .pen: "pencil.tip"
        case .brush: "paintbrush.pointed"
        case .mountain: "mountain.2"
        case .forest: "tree"
        case .settlement: "building.columns"
        case .road: "point.topleft.down.to.point.bottomright.curvepath"
        case .label: "textformat"
        case .eraser: "eraser"
        }
    }
}

private struct ToolTray: View {
    @Binding var selection: MockMapTool
    let axis: Axis

    var body: some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: 4))
            : AnyLayout(VStackLayout(spacing: 4))
        layout {
            ForEach(MockMapTool.allCases) { tool in
                button(for: tool)
            }
        }
        .padding(6)
        .background(Color.odinVellum, in: .rect(cornerRadius: OdinMetrics.cornerRadius + 4))
        .overlay(
            RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius + 4)
                .strokeBorder(Color.odinGold.opacity(0.55), lineWidth: 1)
        )
        .shadow(color: Color.odinInk.opacity(0.12), radius: 10, y: 4)
    }

    private func button(for tool: MockMapTool) -> some View {
        let isOn = tool == selection
        return Button { selection = tool } label: {
            Image(systemName: tool.systemImage)
                .font(.system(size: 17))
                .frame(width: 38, height: 38)
                .foregroundStyle(isOn ? Color.odinParchment : Color.odinInk)
                .background(isOn ? Color.odinForest : .clear, in: .rect(cornerRadius: OdinMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tool.title)
    }
}

// MARK: - Side panels

private struct SelectionPanel: View {
    var body: some View {
        OdinPanel(title: "Selected") {
            OdinLinkRow(title: "Haldor's Reach", subtitle: "Capital · The Ember March")
            VStack(spacing: 8) {
                Button("Open Wiki Entry") {}.buttonStyle(.odinSecondary)
                Button("Move Settlement") {}.buttonStyle(.odinSecondary)
            }
        }
    }
}

private struct LayersPanel: View {
    private let layers = ["Labels", "Settlements", "Roads", "Rivers", "Forests", "Mountains", "Coastline"]

    var body: some View {
        OdinPanel(title: "Layers") {
            VStack(spacing: 10) {
                ForEach(layers, id: \.self) { layer in
                    HStack {
                        Image(systemName: "line.3.horizontal")
                            .font(.caption)
                            .foregroundStyle(Color.odinInkGhost)
                        Text(layer)
                            .font(.odinBody)
                            .foregroundStyle(Color.odinInk)
                        Spacer()
                        Image(systemName: layer == "Roads" ? "eye.slash" : "eye")
                            .font(.footnote)
                            .foregroundStyle(layer == "Roads" ? Color.odinInkGhost : Color.odinForest)
                    }
                    if layer != layers.last { OdinHairline() }
                }
            }
        }
    }
}

private struct BrushPanel: View {
    let tool: MockMapTool
    @Binding var brushSize: Double
    let isCompact: Bool

    private let stamps = ["Town", "City", "Capital", "Ruin", "Tower"]

    var body: some View {
        OdinPanel(title: tool.title) {
            if isCompact {
                HStack(spacing: 20) {
                    sizeSlider
                    stampChips
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    sizeSlider
                    stampChips
                }
            }
        }
    }

    private var sizeSlider: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Size").font(.odinCaption).foregroundStyle(Color.odinInkFaded)
            Slider(value: $brushSize).tint(.odinForest)
        }
    }

    private var stampChips: some View {
        FlowLayout(spacing: 6) {
            ForEach(stamps, id: \.self) { stamp in
                OdinChip(text: stamp, systemImage: stamp == "Capital" ? "checkmark" : nil)
            }
        }
    }
}
