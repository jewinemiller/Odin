import SwiftData
import SwiftUI

/// One timeline: its events in order along a rail, and an editor for the selected event.
/// On a phone the editor opens as a sheet; unfolded, it sits beside the timeline.
struct TimelineDetailView: View {
    let timeline: Timeline

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selectedEvent: TimelineEvent?
    @State private var sheetEvent: TimelineEvent?
    @State private var isEditingTimeline = false
    @State private var isConfirmingDelete = false
    @State private var showsSidePanel = false
    @State private var isAddingAge = false
    @State private var editingAge: TimelineAge?

    var body: some View {
        AdaptiveLayout { layout in
            Group {
                switch layout {
                case .compact: compact
                case .regular, .wide: split(layout)
                }
            }
            .onChange(of: layout, initial: true) { _, new in showsSidePanel = new != .compact }
        }
        .odinKeyboardBar()
        .odinBackground()
        .navigationTitle(timeline.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $sheetEvent) { event in
            EventEditorSheet(event: event) { delete(event) }
        }
        .sheet(isPresented: $isEditingTimeline) { editTimelineSheet }
        .sheet(isPresented: $isAddingAge) { newAgeSheet }
        .sheet(item: $editingAge) { age in editAgeSheet(age) }
        .confirmationDialog("Delete \(timeline.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Timeline", role: .destructive) { deleteTimeline() }
        } message: {
            Text("This deletes the timeline and all of its events.")
        }
    }

    // MARK: Layouts

    private var compact: some View {
        ScrollView {
            eventList(onSelect: openEditor)
                .padding(OdinMetrics.screenPadding)
        }
    }

    private func split(_ layout: LayoutClass) -> some View {
        HStack(alignment: .top, spacing: 20) {
            ScrollView {
                eventList(onSelect: openEditor)
                    .padding(.vertical, OdinMetrics.screenPadding)
            }
            .frame(width: layout == .wide ? 390 : 300)
            ScrollView {
                editorPanel.padding(.vertical, OdinMetrics.screenPadding)
            }
        }
        .padding(.horizontal, OdinMetrics.screenPadding)
    }

    @ViewBuilder
    private var editorPanel: some View {
        if let event = selectedEvent, event.timeline != nil {
            EventEditorForm(event: event) { delete(event) }
                .odinCard(padding: 20)
                .id(event.id)
        } else {
            Text(timeline.events?.isEmpty ?? true ? "Add an event to begin this timeline." : "Choose an event to edit it.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        }
    }

    // MARK: Event list

    @ViewBuilder
    private func eventList(onSelect: @escaping (TimelineEvent) -> Void) -> some View {
        let ages = timeline.sortedAges
        VStack(alignment: .leading, spacing: 16) {
            if !timeline.summary.isEmpty {
                Text(timeline.summary)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
            }
            if timeline.sortedEvents.isEmpty && ages.count <= 1 {
                ForEach(ages) { age in ageHeader(age, onSelect: onSelect) }
                OdinEmptyState(
                    title: "An empty age",
                    message: "Events you add appear here in the order they happened.",
                    actionTitle: "Add the First Event"
                ) { addEvent(then: onSelect) }
            } else {
                ForEach(ages) { age in ageSection(age, onSelect: onSelect) }
                HStack(spacing: 12) {
                    Button("Add Event") { addEvent(then: onSelect) }
                    Button("Add Age") { isAddingAge = true }
                }
                .buttonStyle(.odinSecondary)
            }
        }
    }

    /// An age's header followed by its events on the rail.
    private func ageSection(_ age: TimelineAge, onSelect: @escaping (TimelineEvent) -> Void) -> some View {
        let events = age.sortedEvents
        return VStack(alignment: .leading, spacing: 10) {
            ageHeader(age, onSelect: onSelect)
            if events.isEmpty {
                Text("No events in this age yet.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkGhost)
                    .padding(.bottom, 8)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(events) { event in
                    Button { onSelect(event) } label: {
                        EventRow(event: event, isSelected: event.id == selectedEvent?.id)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete Event", systemImage: "trash", role: .destructive) { delete(event) }
                    }
                }
            }
        }
    }

    /// Tapping an age's header edits it; holding it offers to add an event there.
    private func ageHeader(_ age: TimelineAge, onSelect: @escaping (TimelineEvent) -> Void) -> some View {
        Button { editingAge = age } label: { AgeHeader(age: age) }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Add Event to This Age", systemImage: "plus") { addEvent(to: age, then: onSelect) }
                Button("Edit Age", systemImage: "pencil") { editingAge = age }
            }
    }

    // MARK: Toolbar and sheets

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Add Event", systemImage: "plus") { addEvent(then: openEditor) }
            Menu("Timeline", systemImage: "ellipsis") {
                Button("Edit Timeline", systemImage: "pencil") { isEditingTimeline = true }
                Button("New Age", systemImage: "hourglass.badge.plus") { isAddingAge = true }
                Divider()
                Button("Delete Timeline", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        }
    }

    private var editTimelineSheet: some View {
        NameAndSummarySheet(
            title: "Edit Timeline",
            confirmTitle: "Save",
            namePrompt: "Timeline name",
            summaryPrompt: "Whose history this timeline follows",
            name: timeline.name,
            summary: timeline.summary
        ) { name, summary in
            timeline.name = name
            timeline.summary = summary
        }
    }

    /// Era suggestions come from every timeline in the world, so ages can share a calendar.
    private var worldEras: [EraStyle] {
        timeline.world?.usedEras ?? EraStyle.distinct(in: timeline.sortedAges)
    }

    private var newAgeSheet: some View {
        let defaultName = timeline.nextAgeDefaultName
        return AgeFormSheet(
            title: "New Age",
            confirmTitle: "Add",
            defaultName: defaultName,
            suggestedEras: worldEras
        ) { draft in
            let age = draft.makeAge(defaultName: defaultName)
            context.insert(age)
            timeline.append(age)
        }
    }

    private func editAgeSheet(_ age: TimelineAge) -> some View {
        let canDelete = (timeline.ages?.count ?? 0) > 1
        return AgeFormSheet(
            title: "Edit Age",
            confirmTitle: "Save",
            defaultName: age.displayName,
            suggestedEras: worldEras,
            draft: AgeDraft(age),
            onDelete: canDelete ? { delete(age) } : nil
        ) { draft in
            draft.apply(to: age, defaultName: age.displayName)
        }
    }

    // MARK: Actions

    /// Opens the editor the current layout uses: the side panel if one is showing, else a sheet.
    private func openEditor(_ event: TimelineEvent) {
        selectedEvent = event
        if !showsSidePanel { sheetEvent = event }
    }

    /// Adds an event to an age, the latest one unless another is given. It lands at the age's
    /// starting year, or a year on from the age's latest event, so it appears at the end.
    private func addEvent(to age: TimelineAge? = nil, then open: (TimelineEvent) -> Void) {
        timeline.ensureAges(in: context)
        guard let age = age ?? timeline.currentAge else { return }
        let event = TimelineEvent(year: age.nextYear)
        context.insert(event)
        event.timeline = timeline
        event.age = age
        open(event)
    }

    private func delete(_ event: TimelineEvent) {
        if selectedEvent?.id == event.id { selectedEvent = nil }
        if sheetEvent?.id == event.id { sheetEvent = nil }
        context.delete(event)
    }

    private func delete(_ age: TimelineAge) {
        if selectedEvent?.age == age { selectedEvent = nil }
        context.delete(age)
    }

    private func deleteTimeline() {
        context.delete(timeline)
        dismiss()
    }
}

// MARK: - Age header

private struct AgeHeader: View {
    let age: TimelineAge

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(age.displayName)
                    .odinEngraved(.odinLabel, tracking: 2)
                    .foregroundStyle(Color.odinForest)
                Text(age.calendarDescription)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            Spacer(minLength: 0)
            Image(systemName: "pencil")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.odinGold.opacity(0.5))
                .frame(height: 0.75)
        }
        .contentShape(.rect)
    }
}

// MARK: - Row

private struct EventRow: View {
    let event: TimelineEvent
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TimelineRail(isTurningPoint: event.isTurningPoint, isHighlighted: isSelected)
            card.padding(.bottom, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.displayDate)
                .odinEngraved(.odinSmallLabel, tracking: 1.5)
                .foregroundStyle(Color.odinGold)
            Text(event.displayTitle)
                .font(.odinHeadline)
                .foregroundStyle(event.title.isEmpty ? Color.odinInkGhost : Color.odinInk)
            if !event.summary.isEmpty {
                Text(event.summary)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .lineLimit(2)
            }
        }
        .odinCard(padding: 14)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                    .strokeBorder(Color.odinForest, lineWidth: 1.5)
            }
        }
    }
}
