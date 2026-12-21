import SwiftData
import SwiftUI

/// An entity's important dates, each an event on a timeline: tap one to open its event page,
/// where it can be given an account. Usable while reading.
struct ImportantDatesPanel: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @State private var isAdding = false
    @State private var pendingDelete: TimelineEvent?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OdinPanel(title: "Important Dates") {
                let dates = entity.sortedDates
                if dates.isEmpty {
                    Text("No dates yet. Each one is added to a timeline.")
                        .font(.odinCaption)
                        .foregroundStyle(Color.odinInkFaded)
                }
                ForEach(dates) { event in
                    NavigationLink(value: EventRoute(event: event)) { DateRow(event: event) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete Event", systemImage: "trash", role: .destructive) { pendingDelete = event }
                        }
                }
            }
            Button("Add an Important Date") { isAdding = true }
                .buttonStyle(.odinSecondary)
        }
        .sheet(isPresented: $isAdding) { AddDateSheet(entity: entity) }
        .confirmationDialog(
            "Delete \(pendingDelete?.displayTitle ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Event", role: .destructive) {
                if let pendingDelete { context.delete(pendingDelete) }
                pendingDelete = nil
            }
        } message: {
            Text("It is removed from its timeline too.")
        }
    }
}

/// A date in the list: what happened, then when and on which timeline.
private struct DateRow: View {
    let event: TimelineEvent

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.displayTitle)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                detail
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
        .contentShape(.rect)
    }

    /// "1012 CE · The Reckoning of the March", the date in gold.
    private var detail: Text {
        let timeline = event.timeline?.name ?? ""
        let date = Text(event.displayDate).foregroundStyle(Color.odinGold)
        return timeline.isEmpty ? date : Text("\(date) · \(timeline)")
    }
}

// MARK: - Adding

/// Adds an important date: what happened, and where it falls on one of the world's timelines.
private struct AddDateSheet: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var timeline: Timeline?
    @State private var age: TimelineAge?
    @State private var year: Int?

    init(entity: Entity) {
        self.entity = entity
        let timeline = entity.world?.sortedTimelines.first
        _title = State(initialValue: entity.name.trimmed.isEmpty ? "" : entity.name.trimmed + " ")
        _timeline = State(initialValue: timeline)
        _age = State(initialValue: timeline?.currentAge)
    }

    private var timelines: [Timeline] { entity.world?.sortedTimelines ?? [] }

    private var canAdd: Bool {
        !title.trimmed.isEmpty && age != nil && year != nil
    }

    var body: some View {
        OdinFormSheet(title: "Important Date", confirmTitle: "Add", canConfirm: canAdd, onConfirm: add) {
            if timelines.isEmpty {
                Text("This world has no timelines yet. Add one on the world's page, then come back to add dates to it.")
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
            } else {
                fields
            }
        }
    }

    @ViewBuilder
    private var fields: some View {
        OdinField(label: "Event") {
            TextField(titlePrompt, text: $title)
                .font(.odinHeadline)
                .odinTextInput()
        }
        Text("As it will appear on the timeline. You can write its account on the event's page.")
            .font(.odinCaption)
            .foregroundStyle(Color.odinInkFaded)
        if timelines.count > 1 {
            OdinField(label: "Timeline") {
                menu(selection: $timeline, options: timelines) { $0.name }
            }
            .onChange(of: timeline) { _, new in age = new?.currentAge }
        }
        if let ages = timeline?.sortedAges, ages.count > 1 {
            OdinField(label: "Age") {
                menu(selection: $age, options: ages) { $0.displayName }
            }
        }
        OdinField(label: "Year") {
            HStack(spacing: 6) {
                if age?.eraBeforeYear == true { era }
                OdinYearField(year: $year, prompt: "Year")
                if age?.eraBeforeYear == false { era }
            }
        }
        .frame(maxWidth: 220, alignment: .leading)
    }

    private var titlePrompt: String {
        entity.kind == .character ? "Birth of \(entity.displayName)" : "Founding of \(entity.displayName)"
    }

    @ViewBuilder
    private var era: some View {
        if let era = age?.era, !era.isEmpty {
            Text(era)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private func menu<Option: Hashable>(selection: Binding<Option?>, options: [Option], title: @escaping (Option) -> String) -> some View {
        Picker("", selection: selection) {
            ForEach(options, id: \.self) { Text(title($0)).tag(Optional($0)) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func add() {
        guard let age, let year else { return }
        entity.addImportantDate(titled: title.trimmed, in: age, year: year, context: context)
    }
}
