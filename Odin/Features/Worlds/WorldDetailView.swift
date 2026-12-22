import SwiftData
import SwiftUI

/// A single world: its description, its timelines and calendars, its peoples and powers, its
/// places and its maps.
struct WorldDetailView: View {
    let world: World

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isCreatingTimeline = false
    @State private var isEditingWorld = false
    @State private var isConfirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
                header
                OrnamentDivider()
                timelines
                CalendarsSection(world: world)
                EntityKindsSection(world: world, title: "Peoples and Powers", kinds: EntityKind.peoples)
                EntityKindsSection(world: world, title: "Places", kinds: [.location])
                MapsSection(world: world)
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth(900)
        }
        .odinBackground()
        .navigationTitle(world.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $isCreatingTimeline) { newTimelineSheet }
        .sheet(isPresented: $isEditingWorld) { editWorldSheet }
        .confirmationDialog("Delete \(world.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete World", role: .destructive) { deleteWorld() }
        } message: {
            Text("This deletes the world and everything in it: timelines, events, calendars, characters, groups, factions, locations and maps.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 18) {
            OdinMonogram(name: world.name, size: 76)
            VStack(alignment: .leading, spacing: 6) {
                Text(world.name)
                    .font(.odinPageTitle)
                    .foregroundStyle(Color.odinInk)
                if !world.summary.isEmpty {
                    Text(world.summary)
                        .font(.odinBody)
                        .foregroundStyle(Color.odinInkFaded)
                }
            }
        }
    }

    @ViewBuilder
    private var timelines: some View {
        let items = world.sortedTimelines
        if items.isEmpty {
            OdinEmptyState(
                title: "No timelines yet",
                message: "Give each people, realm or story its own timeline. They can run side by side.",
                actionTitle: "Add a Timeline"
            ) { isCreatingTimeline = true }
        } else {
            OdinSectionHeader(title: "Timelines")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16)], spacing: 16) {
                ForEach(items) { timeline in
                    NavigationLink(value: timeline) { TimelineCard(timeline: timeline) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete Timeline", systemImage: "trash", role: .destructive) {
                                context.delete(timeline)
                            }
                        }
                }
            }
            Button("Add a Timeline") { isCreatingTimeline = true }
                .buttonStyle(.odinSecondary)
                .frame(maxWidth: 300)
                .frame(maxWidth: .infinity)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu("World", systemImage: "ellipsis") {
                Button("Edit World", systemImage: "pencil") { isEditingWorld = true }
                Button("New Timeline", systemImage: "plus") { isCreatingTimeline = true }
                Divider()
                Button("Delete World", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        }
    }

    private var newTimelineSheet: some View {
        TimelineFormSheet(suggestedEras: world.usedEras, calendars: world.sortedCalendars) { name, summary, firstAge in
            let timeline = Timeline(name: name, summary: summary)
            context.insert(timeline)
            timeline.world = world
            timeline.append(firstAge.makeAge(defaultName: TimelineAge.defaultName(at: 0), in: context))
        }
    }

    private var editWorldSheet: some View {
        NameAndSummarySheet(
            title: "Edit World",
            confirmTitle: "Save",
            namePrompt: "World name",
            summaryPrompt: "A few words on what this world is",
            name: world.name,
            summary: world.summary
        ) { name, summary in
            world.name = name
            world.summary = summary
        }
    }

    private func deleteWorld() {
        context.delete(world)
        dismiss()
    }
}

private struct TimelineCard: View {
    let timeline: Timeline

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "hourglass")
                    .foregroundStyle(Color.odinGold)
                Text(timeline.name)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Color.odinInkGhost)
            }
            if !timeline.summary.isEmpty {
                Text(timeline.summary)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
                    .lineLimit(2)
            }
            Text(detailLine)
                .font(.odinCaption)
                .foregroundStyle(Color.odinGold)
        }
        .odinCard(padding: 16)
    }

    private var detailLine: String {
        let count = timeline.events?.count ?? 0
        let events = count == 1 ? "1 event" : "\(count) events"
        return "\(events) · \(timeline.spanDescription)"
    }
}
