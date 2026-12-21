import SwiftData
import SwiftUI

/// A calendar's page: its name, the units its year divides into (in order, each a number of days
/// or divided into sub-units), and how its dates are written. Changes save as you type.
struct CalendarEditor: View {
    @Bindable var calendar: WorldCalendar

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                OdinField(label: "Name") {
                    TextField("The Reckoning of Kings", text: $calendar.name)
                        .font(.odinHeadline)
                        .odinTextInput()
                }
                divisions
                CalendarFormatFields(calendar: calendar)
                deleteButton
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth(720)
        }
        .odinBackground()
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete \(calendar.displayName)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Calendar", role: .destructive) {
                dismiss()
                context.delete(calendar)
            }
        } message: {
            Text("Ages that use it will show years only. Their events keep their days, should you give the age a calendar again.")
        }
    }

    // MARK: Divisions

    private var divisions: some View {
        VStack(alignment: .leading, spacing: 12) {
            OdinSectionHeader(title: "Divisions of the Year")
                .padding(.top, 8)
            Text("Seasons, months, or whatever this world counts by, earliest first. Any unit can be divided into smaller ones; a unit that isn't is a number of days.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
            ForEach(Array(calendar.outline.enumerated()), id: \.element.unit.id) { _, entry in
                CalendarUnitRow(calendar: calendar, unit: entry.unit, level: entry.level)
            }
            if calendar.topUnits.isEmpty {
                OdinField(label: "Days in a year") {
                    PositiveNumberField(value: $calendar.daysWithoutUnits, prompt: "365")
                }
                .frame(maxWidth: 200, alignment: .leading)
            }
            Button("Add a Unit") { calendar.addUnit(under: nil, context: context) }
                .buttonStyle(.odinSecondary)
                .frame(maxWidth: 300)
            Text("A year is \(calendar.yearLength) days.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
    }

    private var deleteButton: some View {
        Button("Delete Calendar", role: .destructive) { isConfirmingDelete = true }
            .font(.odinLabel)
            .foregroundStyle(Color.odinEmber)
            .padding(.top, 8)
    }
}

/// One unit in the editor, indented by its level: its name, its days (or, when divided, its
/// sub-units' total), and a menu to reorder, divide or delete it.
private struct CalendarUnitRow: View {
    let calendar: WorldCalendar
    @Bindable var unit: CalendarUnit
    let level: Int

    @Environment(\.modelContext) private var context

    var body: some View {
        OdinField(label: label) {
            HStack(spacing: 10) {
                TextField(level == 1 ? "Spring, Firstmonth…" : "Name", text: $unit.name)
                    .odinTextInput()
                if !unit.isDivided {
                    PositiveNumberField(value: $unit.length, prompt: "30")
                        .frame(width: 52)
                    Text("days")
                        .foregroundStyle(Color.odinInkFaded)
                }
                menu
            }
        }
        .padding(.leading, CGFloat(level - 1) * 22)
    }

    /// "Unit · days 1–90", or for a sub-unit "Within Spring · days 1–30".
    private var label: String {
        let start = calendar.start(of: unit)
        let days = "days \(start)–\(start + unit.days - 1)"
        guard let parent = unit.parent else { return "Unit · \(days)" }
        return "Within \(parent.displayName) · \(days)"
    }

    private var menu: some View {
        Menu {
            Button("Move Earlier", systemImage: "arrow.up") { unit.move(by: -1) }
                .disabled(!unit.canMove(by: -1))
            Button("Move Later", systemImage: "arrow.down") { unit.move(by: 1) }
                .disabled(!unit.canMove(by: 1))
            Button("Divide into Sub-units", systemImage: "plus") {
                calendar.addUnit(under: unit, context: context)
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { context.delete(unit) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(Color.odinForest)
        }
    }
}

/// The date format: a text field, tokens to add to it, and how a few days of the year read.
private struct CalendarFormatFields: View {
    @Bindable var calendar: WorldCalendar

    private var sampleDays: [Int] {
        let length = calendar.yearLength
        return Array(Set([1, (length + 1) / 2, length])).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OdinSectionHeader(title: "How Dates Are Written")
                .padding(.top, 8)
            OdinField(label: "Format") {
                TextField(CalendarFormat.defaultFormat(for: calendar), text: $calendar.dateFormat)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .odinTextInput()
            }
            Text("Tap to add. “Unit” is the smallest unit a day falls in; level 1 is the year's own units. Leave the format empty to write dates as \(CalendarFormat.defaultFormat(for: calendar)).")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
            FlowLayout(spacing: 8) {
                ForEach(CalendarFormat.tokens(for: calendar), id: \.token) { token in
                    Button { insert(token.token) } label: {
                        OdinChip(text: token.label, systemImage: "plus")
                    }
                    .buttonStyle(.plain)
                }
            }
            OdinPanel(title: "Reads As") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(sampleDays, id: \.self) { day in
                        HStack(alignment: .firstTextBaseline) {
                            Text("Day \(day)")
                                .font(.odinCaption)
                                .foregroundStyle(Color.odinInkFaded)
                                .frame(width: 70, alignment: .leading)
                            Text(calendar.sample(day: day))
                                .font(.odinBody)
                                .foregroundStyle(Color.odinInk)
                        }
                    }
                }
            }
        }
    }

    private func insert(_ token: String) {
        let current = calendar.dateFormat
        let separator = current.isEmpty || current.hasSuffix(" ") ? "" : " "
        calendar.dateFormat = current + separator + token
    }
}

/// A whole number of at least 1, such as a count of days. Can be emptied while typing; the value
/// keeps its last number until a new one is typed.
struct PositiveNumberField: View {
    @Binding var value: Int
    var prompt = "1"

    var body: some View {
        OdinYearField(year: Binding(
            get: { value },
            set: { if let new = $0, new > 0 { value = new } }
        ), prompt: prompt)
    }
}
