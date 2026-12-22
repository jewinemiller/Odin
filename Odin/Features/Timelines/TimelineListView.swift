import SwiftData
import SwiftUI

/// A world's timelines, oldest first.
struct TimelineListView: View {
    let world: World

    @Environment(\.modelContext) private var context
    @State private var isCreating = false

    var body: some View {
        OdinListPage(title: "Timelines") {
            if world.sortedTimelines.isEmpty { emptyState } else { cards }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Timeline", systemImage: "plus") { isCreating = true }
            }
        }
        .sheet(isPresented: $isCreating) { newTimelineSheet }
    }

    private var emptyState: some View {
        OdinEmptyState(
            title: "No timelines yet",
            message: "Give each people, realm or story its own timeline. They can run side by side.",
            actionTitle: "Add a Timeline"
        ) { isCreating = true }
    }

    private var cards: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16)], spacing: 16) {
            ForEach(world.sortedTimelines) { timeline in
                NavigationLink(value: timeline) { TimelineCard(timeline: timeline) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete Timeline", systemImage: "trash", role: .destructive) { context.delete(timeline) }
                    }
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
