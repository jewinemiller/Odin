import SwiftData
import SwiftUI

/// One timeline: its events in order along a rail, grouped by age.
/// On a phone an event opens as its own page; unfolded, its page sits beside the timeline.
struct TimelineDetailView: View {
    let timeline: Timeline

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selectedEvent: TimelineEvent?
    /// The event page pushed on a phone.
    @State private var route: EventRoute?
    /// Whether the side panel's event is being edited.
    @State private var isEditingPanel = false
    @State private var panelHasValidYear = true
    @State private var isEditingTimeline = false
    @State private var isConfirmingDelete = false
    @State private var showsSidePanel = false
    @State private var isAddingAge = false
    @State private var editingAge: TimelineAge?
    @State private var isArranging = false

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
        .navigationDestination(item: $route) { EventScreen(event: $0.event, startsEditing: $0.startsEditing) }
        .sheet(isPresented: $isEditingTimeline) { editTimelineSheet }
        .sheet(isPresented: $isAddingAge) { newAgeSheet }
        .sheet(isPresented: $isArranging) { ArrangeEventsSheet(timeline: timeline) }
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
            eventList()
                .padding(OdinMetrics.screenPadding)
        }
    }

    private func split(_ layout: LayoutClass) -> some View {
        HStack(alignment: .top, spacing: OdinMetrics.sectionSpacing) {
            ScrollView {
                eventList()
                    .padding(.vertical, OdinMetrics.screenPadding)
            }
            .frame(width: layout == .wide ? 390 : 300)
            eventPanel
        }
        .padding(.horizontal, OdinMetrics.screenPadding)
    }

    /// The selected event's page, read or edited in place.
    @ViewBuilder
    private var eventPanel: some View {
        if let event = selectedEvent, event.timeline != nil {
            EventPage(event: event, isEditing: $isEditingPanel, hasValidYear: $panelHasValidYear) { delete(event) }
                .id(event.id)
        } else {
            Text(timeline.events?.isEmpty ?? true ? "Add an event to begin this timeline." : "Choose an event to read it.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .frame(maxWidth: .infinity)
                .padding(.top, 60 + OdinMetrics.screenPadding)
        }
    }

    // MARK: Event list

    @ViewBuilder
    private func eventList() -> some View {
        let ages = timeline.sortedAges
        VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
            if !timeline.summary.isEmpty {
                Text(timeline.summary)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
            }
            if timeline.sortedEvents.isEmpty && ages.count <= 1 {
                ForEach(ages) { age in ageHeader(age) }
                OdinEmptyState(
                    title: "An empty age",
                    message: "Events you add appear here in the order they happened.",
                    actionTitle: "Add the First Event"
                ) { addEvent() }
            } else {
                ForEach(ages) { age in ageSection(age) }
                HStack(spacing: OdinMetrics.cardSpacing) {
                    Button("Add Event") { addEvent() }
                    Button("Add Age") { isAddingAge = true }
                }
                .buttonStyle(.odinSecondary)
            }
        }
    }

    /// An age's header followed by its events on the rail.
    private func ageSection(_ age: TimelineAge) -> some View {
        let events = age.sortedEvents
        return VStack(alignment: .leading, spacing: OdinMetrics.cardSpacing) {
            ageHeader(age)
            if events.isEmpty {
                Text("No events in this age yet.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkGhost)
                    .padding(.bottom, 8)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(events) { event in
                    Button { open(event) } label: {
                        EventRow(event: event, isSelected: event.id == selectedEvent?.id)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { eventMenu(event) }
                }
            }
        }
    }

    /// Long-press actions on an event: reorder it within its year, or delete it.
    @ViewBuilder
    private func eventMenu(_ event: TimelineEvent) -> some View {
        if event.canMoveEarlierInYear {
            Button("Move Earlier in Year", systemImage: "arrow.up") { event.moveInYear(by: -1) }
        }
        if event.canMoveLaterInYear {
            Button("Move Later in Year", systemImage: "arrow.down") { event.moveInYear(by: 1) }
        }
        Button("Delete Event", systemImage: "trash", role: .destructive) { delete(event) }
    }

    /// Tapping an age's header edits it; holding it offers to add an event there.
    private func ageHeader(_ age: TimelineAge) -> some View {
        Button { editingAge = age } label: { AgeHeader(age: age) }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Add Event to This Age", systemImage: "plus") { addEvent(to: age) }
                Button("Edit Age", systemImage: "pencil") { editingAge = age }
            }
    }

    // MARK: Toolbar and sheets

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if showsSidePanel, selectedEvent != nil {
                OdinEditToggle(isEditing: $isEditingPanel, canFinish: panelHasValidYear)
            }
            Button("Add Event", systemImage: "plus") { addEvent() }
            Menu("Timeline", systemImage: "ellipsis") {
                Button("Edit Timeline", systemImage: "pencil") { isEditingTimeline = true }
                Button("New Age", systemImage: "hourglass.badge.plus") { isAddingAge = true }
                Button("Arrange Events", systemImage: "arrow.up.arrow.down") { isArranging = true }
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
            suggestedEras: worldEras,
            calendars: timeline.world?.sortedCalendars ?? []
        ) { draft in
            timeline.append(draft.makeAge(defaultName: defaultName, in: context))
        }
    }

    private func editAgeSheet(_ age: TimelineAge) -> some View {
        let canDelete = (timeline.ages?.count ?? 0) > 1
        return AgeFormSheet(
            title: "Edit Age",
            confirmTitle: "Save",
            defaultName: age.displayName,
            suggestedEras: worldEras,
            calendars: timeline.world?.sortedCalendars ?? [],
            draft: AgeDraft(age),
            onDelete: canDelete ? { delete(age) } : nil
        ) { draft in
            draft.apply(to: age, defaultName: age.displayName)
        }
    }

    // MARK: Actions

    /// Opens an event where the layout shows it: in the side panel if there is one, else as its own page.
    private func open(_ event: TimelineEvent, editing: Bool = false) {
        selectedEvent = event
        if showsSidePanel {
            isEditingPanel = editing
            panelHasValidYear = true
        } else {
            route = EventRoute(event: event, startsEditing: editing)
        }
    }

    /// Adds an event to an age, the latest one unless another is given. It lands at the age's
    /// starting year, or a year on from the age's latest event, so it appears at the end.
    private func addEvent(to age: TimelineAge? = nil) {
        timeline.ensureAges(in: context)
        guard let age = age ?? timeline.currentAge else { return }
        open(age.addEvent(year: age.nextYear, context: context), editing: true)
    }

    private func delete(_ event: TimelineEvent) {
        if selectedEvent?.id == event.id { selectedEvent = nil }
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
            card.padding(.bottom, OdinMetrics.cardSpacing)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.displayDate)
                .odinEngraved(.odinSmallLabel, tracking: 1.5)
                .foregroundStyle(Color.odinGold)
            Text(event.headline)
                .font(.odinHeadline)
                .foregroundStyle(event.title.isEmpty ? Color.odinInkGhost : Color.odinInk)
            if !event.summary.isEmpty {
                Text(References.plainText(event.summary, in: event.timeline?.world))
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
