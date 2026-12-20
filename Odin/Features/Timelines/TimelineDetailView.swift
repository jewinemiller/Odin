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
        .odinBackground()
        .navigationTitle(timeline.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $sheetEvent) { event in
            EventEditorSheet(event: event) { delete(event) }
        }
        .sheet(isPresented: $isEditingTimeline) { editTimelineSheet }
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
        let events = timeline.sortedEvents
        VStack(alignment: .leading, spacing: 16) {
            if !timeline.summary.isEmpty {
                Text(timeline.summary)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
            }
            if events.isEmpty {
                OdinEmptyState(
                    title: "An empty age",
                    message: "Events you add appear here in order of their year.",
                    actionTitle: "Add the First Event"
                ) { addEvent(then: onSelect) }
            } else {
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
                Button("Add Event") { addEvent(then: onSelect) }
                    .buttonStyle(.odinSecondary)
            }
        }
    }

    // MARK: Toolbar and sheets

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Add Event", systemImage: "plus") { addEvent(then: openEditor) }
            Menu("Timeline", systemImage: "ellipsis") {
                Button("Edit Timeline", systemImage: "pencil") { isEditingTimeline = true }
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

    // MARK: Actions

    /// Opens the editor the current layout uses: the side panel if one is showing, else a sheet.
    private func openEditor(_ event: TimelineEvent) {
        selectedEvent = event
        if !showsSidePanel { sheetEvent = event }
    }

    /// New events land one year after the latest event, so they appear at the end.
    private func addEvent(then open: (TimelineEvent) -> Void) {
        let nextYear = (timeline.sortedEvents.last?.year ?? 0) + 1
        let event = TimelineEvent(year: nextYear)
        context.insert(event)
        event.timeline = timeline
        open(event)
    }

    private func delete(_ event: TimelineEvent) {
        if selectedEvent?.id == event.id { selectedEvent = nil }
        if sheetEvent?.id == event.id { sheetEvent = nil }
        context.delete(event)
    }

    private func deleteTimeline() {
        context.delete(timeline)
        dismiss()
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
