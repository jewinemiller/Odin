import SwiftUI

/// Shown over the foot of the map while the river tool is in use: what to do next, whether the
/// settings are for the whole river (or branch) or one segment of it, how that winds and widens, and
/// buttons to add a branch, draw on the river, start it from a lake or streams, remove the selected point or a segment's settings, finish the river, drop
/// the changes, or delete a branch or a river being edited. Its width, how that varies and its
/// roughness are in the strip below.
struct RiverControls: View {
    let controller: MapCanvasController
    /// Of the river, branch or segment the controls are for.
    @Binding var style: RiverStyle
    /// What draws on the river.
    @Binding var paintTool: RiverPaintTool

    var body: some View {
        Group {
            if river.isPainting { paintControls } else { riverControls }
        }
        .frame(maxWidth: 720)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.odinParchment)
        .overlay(alignment: .top) { OdinHairline() }
    }

    /// Islands and the eraser are in the strip below, with the brush's size and roughness.
    private var paintControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(paintHint)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Done") { controller.changeRiver { $0.setPainting(false) } }
                    .font(.odinHeadline)
                    .bold()
            }
            .frame(minHeight: 36)
            HStack(spacing: 8) {
                ForEach(RiverPaintTool.allCases.filter { $0 != .land && $0 != .eraser }, id: \.self) { choice in
                    Button { paintTool = choice } label: { RiverPaintIcon(tool: choice, isSelected: paintTool == choice) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.rawValue)
                        .accessibilityAddTraits(paintTool == choice ? .isSelected : [])
                }
            }
        }
    }

    private var paintHint: String {
        switch paintTool {
        case .land: "Islands: draw land in the river."
        case .eraser: "Eraser: rub out anything drawn on the river."
        case .sand: "Sand: draw sandbars and beaches in the river."
        case .lake: "Lake: draw open water anywhere along the river."
        case .marsh: "Marsh: draw reeds over land or water."
        case .rapids: "Rapids: draw broken water in the river."
        case .waterfall: "Waterfall: tap the river to set one, or tap one to remove it."
        case .oxbow: "Oxbow Lake: tap beside the river. Brush Size sets its width."
        }
    }

    private var riverControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(hint)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                actions
            }
            .font(.odinHeadline)
            .frame(minHeight: 36)
            HStack(spacing: 12) {
                scopePicker
                iconButton("Add Branch", systemImage: "arrow.triangle.branch") { controller.changeRiver { $0.setAddingBranch(!$0.isAddingBranch) } }
                    .foregroundStyle(river.isAddingBranch ? Color.odinGold : river.isRiver ? Color.odinForest : Color.odinInkGhost)
                    .disabled(!river.isRiver)
                    .accessibilityAddTraits(river.isAddingBranch ? .isSelected : [])
                iconButton("Draw on River", systemImage: "paintbrush.pointed") { controller.changeRiver { $0.setPainting(true) } }
                    .foregroundStyle(river.isRiver ? Color.odinForest : Color.odinInkGhost)
                    .disabled(!river.isRiver)
                iconButton("Reverse Flow", systemImage: "arrow.left.arrow.right") { style.isReversed.toggle() }
                    .disabled(isSegment || !river.isRiver)
                featureMenu
            }
            sliders
        }
    }

    /// Ways to start the river, and lines to show its flow.
    private var featureMenu: some View {
        Menu("More for This River", systemImage: "ellipsis.circle") {
            Toggle("Flow Lines", systemImage: "water.waves", isOn: Binding { river.hasFlowLines } set: { _ in controller.changeRiver { $0.toggleFlowLines() } })
            Section("Where It Starts") {
                Button("Headwaters", systemImage: "arrow.triangle.merge") { controller.changeRiver { $0.addHeadwaters() } }
                Button("Lake", systemImage: "drop.fill") { controller.changeRiver { $0.addSource(isSpring: false) } }
                Button("Spring", systemImage: "drop") { controller.changeRiver { $0.addSource(isSpring: true) } }
            }
            .disabled(!river.isRiver)
        }
        .labelStyle(.iconOnly)
        .font(.odinHeadline)
        .frame(minWidth: 40, minHeight: 36)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var actions: some View {
        if isSegment {
            Button("Reset Segment", systemImage: "arrow.counterclockwise") { controller.changeRiver { $0.resetSegment() } }
                .labelStyle(.iconOnly)
                .disabled(!river.canResetSegment)
        } else {
            Button("Remove Point", systemImage: "minus.circle") { controller.changeRiver { $0.removePoint() } }
                .labelStyle(.iconOnly)
                .disabled(!river.canRemovePoint)
        }
        if river.isBranch {
            deleteButton("Delete Branch") { controller.changeRiver { $0.deleteBranch() } }
        } else if !river.isNew {
            deleteButton("Delete River", action: controller.deleteRiver)
        }
        Button("Cancel", action: controller.cancelRiver)
            .disabled(river.isEmpty)
        Button("Finish", action: controller.finishRiver)
            .bold()
            .disabled(!river.isRiver)
    }

    private func deleteButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: "trash", role: .destructive, action: action)
            .labelStyle(.iconOnly)
            .foregroundStyle(Color.odinEmber)
    }

    private func iconButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.odinHeadline)
            .frame(minWidth: 40, minHeight: 36)
            .contentShape(.rect)
    }

    private var scopePicker: some View {
        Picker("Settings For", selection: scope) {
            Text(river.isBranch ? "Branch" : "River").tag(false)
            Text("Segment").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .disabled(!river.isRiver)
    }

    private var scope: Binding<Bool> {
        Binding { isSegment } set: { isOn in
            controller.changeRiver { isOn ? $0.selectAnySegment() : $0.select(segment: nil) }
        }
    }

    private var sliders: some View {
        HStack(spacing: 12) {
            MapSlider(title: "Meander", value: $style.meander, range: RiverStyle.meanders, minWidth: 90)
            MapSlider(title: "Widening", value: $style.widening, range: RiverStyle.widenings, minWidth: 90)
            MapSlider(title: "Widening Speed", value: $style.wideningSpeed, range: 0...1, minWidth: 90)
                .disabled(style.widening == 0)
        }
    }

    private var river: RiverDraft { controller.river }

    private var isSegment: Bool { river.segment != nil }

    private var hint: String {
        if river.isAddingBranch { return "Drag from the river to where the branch ends, or just tap the river." }
        if isSegment { return "Tap a stretch of the river to change just that part." }
        if river.isBranch { return "Drag points to reshape the branch. Tap the river to go back to it." }
        return switch river.points.count {
        case 0: "Tap where a new river starts, or tap a river to change it."
        case 1: "Tap where it goes next."
        default: "Drag points or the river to reshape it. Tap a point to select it."
        }
    }
}

/// Something to draw on a river, as a small tile of map.
private struct RiverPaintIcon: View {
    let tool: RiverPaintTool
    let isSelected: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(tool == .marsh ? Color.odinReed : Color.odinInk)
            .mapToolTile(background, isSelected: isSelected)
    }

    private var symbol: String {
        switch tool {
        case .land: "oval.fill"
        case .eraser: "eraser"
        case .sand: "circle.dotted"
        case .lake: "drop"
        case .marsh: "leaf"
        case .rapids: "water.waves"
        case .waterfall: "arrow.down.to.line"
        case .oxbow: "moon"
        }
    }

    private var background: Color {
        switch tool {
        case .sand: .odinSand
        case .rapids, .waterfall, .lake: .odinOcean
        case .land, .eraser, .marsh, .oxbow: .odinLand
        }
    }
}
