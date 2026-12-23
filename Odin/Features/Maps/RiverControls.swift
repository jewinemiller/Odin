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
            // Which way it flows and its segments are one river's own.
            kept.style.isReversed = false
            kept.style.clearSegments()
            UserDefaults.standard.set(try? JSONEncoder().encode(kept), forKey: key)
        }
    }
}

/// Shown over the foot of the map while the river tool is in use: what to do next, whether the
/// settings are for the whole river or one segment of it, those settings a few at a time, and buttons
/// to remove the selected point or a segment's settings, finish the river, drop the changes, or delete
/// a river being edited. The width and roughness are in the strip below.
struct RiverControls: View {
    let controller: MapCanvasController
    /// Of the selected segment, or of the whole river when none is.
    @Binding var style: RiverStyle
    @State private var group = Group.shape

    /// Settings shown together, as there isn't room for all of them.
    private enum Group: String, CaseIterable {
        case shape = "Shape"
        case branches = "Branches"
    }

    var body: some View {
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
                groupPicker
                Button("Reverse Flow", systemImage: "arrow.left.arrow.right") { style.isReversed.toggle() }
                    .labelStyle(.iconOnly)
                    .font(.odinHeadline)
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(.rect)
                    .disabled(isSegment || !controller.riverHasDirection)
            }
            sliders
        }
        .frame(maxWidth: 720)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.odinParchment)
        .overlay(alignment: .top) { OdinHairline() }
    }

    @ViewBuilder
    private var actions: some View {
        if isSegment {
            Button("Reset Segment", systemImage: "arrow.counterclockwise", action: controller.resetSegment)
                .labelStyle(.iconOnly)
                .disabled(!controller.canResetSegment)
        } else {
            Button("Remove Point", systemImage: "minus.circle", action: controller.removeSelectedPoint)
                .labelStyle(.iconOnly)
                .disabled(!controller.canRemovePoint)
        }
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

    private var scopePicker: some View {
        Picker("Settings For", selection: scope) {
            Text("River").tag(false)
            Text("Segment").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .disabled(!controller.canSelectSegments)
    }

    private var groupPicker: some View {
        Picker("Settings", selection: $group) {
            ForEach(Group.allCases, id: \.self) { Text($0.rawValue) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    private var scope: Binding<Bool> {
        Binding { isSegment } set: { $0 ? controller.selectAnySegment() : controller.selectSegment(nil) }
    }

    private var sliders: some View {
        HStack(spacing: 12) {
            switch group {
            case .shape:
                slider("Meander", \.meander, in: RiverStyle.meanders)
                slider("Widening", \.widening, in: RiverStyle.widenings)
                slider("Widening Speed", \.wideningSpeed)
                    .disabled(style.widening == 0)
            case .branches:
                slider("Tributaries", \.tributaries)
                slider("Tributary Length", \.tributaryLength)
                    .disabled(style.tributaries == 0)
                // Only the river as a whole has a mouth.
                slider("Delta", \.delta)
                    .disabled(isSegment)
            }
        }
    }

    private func slider(_ title: String, _ setting: WritableKeyPath<RiverStyle, Double>, in range: ClosedRange<Double> = 0...1) -> some View {
        MapSlider(title: title, value: $style[dynamicMember: setting], range: range, minWidth: 90)
    }

    private var isSegment: Bool { controller.selectedSegment != nil }

    private var pointCount: Int { controller.riverPoints.count }

    private var hint: String {
        if isSegment { return "Tap a stretch of the river to change just that part." }
        return switch pointCount {
        case 0: "Tap where a new river starts, or tap a river to change it."
        case 1: "Tap where it goes next."
        default: "Drag points or the river to reshape it. Tap a point to select it."
        }
    }
}
