import SwiftData
import SwiftUI

/// Home screen: every world the user has made.
struct WorldsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \World.createdAt, order: .reverse) private var worlds: [World]
    @State private var isCreatingWorld = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OdinMetrics.sectionSpacing) {
                    header
                    content
                }
                .padding(OdinMetrics.screenPadding)
            }
            .odinBackground()
            .toolbar { toolbar }
            .navigationDestination(for: World.self) { WorldDetailView(world: $0) }
            .navigationDestination(for: Timeline.self) { TimelineDetailView(timeline: $0) }
            .navigationDestination(for: EntityListRoute.self) { EntityListView(world: $0.world, kind: $0.kind) }
            .navigationDestination(for: EntityRoute.self) { EntityScreen(entity: $0.entity, startsEditing: $0.startsEditing) }
            .navigationDestination(for: WorldCalendar.self) { CalendarEditor(calendar: $0) }
            .navigationDestination(for: EventRoute.self) { EventScreen(event: $0.event, startsEditing: $0.startsEditing) }
            .navigationDestination(for: DesignReferenceView.Route.self) { _ in DesignReferenceView() }
            .navigationDestination(for: MockupPage.self) { $0.screen }
            .sheet(isPresented: $isCreatingWorld) { newWorldSheet }
        }
        .task { await runSnapshotsIfRequested() }
    }

    private var header: some View {
        VStack(spacing: 10) {
            OdinEmblem(size: 110)
            Text("Odin")
                .font(.odinDisplay)
                .tracking(6)
                .foregroundStyle(Color.odinInk)
            Text("Shape worlds. Tell their tales.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var content: some View {
        if worlds.isEmpty {
            OdinEmptyState(
                title: "No worlds yet",
                message: "A world holds everything you make: its timelines, peoples, places and stories.",
                actionTitle: "Forge a New World"
            ) { isCreatingWorld = true }
        } else {
            OdinSectionHeader(title: "Your Worlds")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16)], spacing: 16) {
                ForEach(worlds) { world in
                    NavigationLink(value: world) { WorldCard(world: world) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete World", systemImage: "trash", role: .destructive) {
                                context.delete(world)
                            }
                        }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            NavigationLink(value: DesignReferenceView.Route()) {
                Label("Design Reference", systemImage: "paintpalette")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("New World", systemImage: "plus") { isCreatingWorld = true }
        }
    }

    private var newWorldSheet: some View {
        NameAndSummarySheet(
            title: "New World",
            confirmTitle: "Create",
            namePrompt: "Eldmere",
            summaryPrompt: "A few words on what this world is"
        ) { name, summary in
            context.insert(World(name: name, summary: summary))
        }
    }

    private func runSnapshotsIfRequested() async {
        #if DEBUG
        if MockupSnapshotter.isRequested { await MockupSnapshotter.run() }
        #endif
    }
}

private struct WorldCard: View {
    let world: World

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            OdinMonogram(name: world.name, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(world.name)
                    .font(.odinTitle)
                    .foregroundStyle(Color.odinInk)
                if !world.summary.isEmpty {
                    Text(world.summary)
                        .font(.odinBody)
                        .foregroundStyle(Color.odinInkFaded)
                        .lineLimit(2)
                }
                Text(countLabel)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinGold)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .odinCard()
    }

    private var countLabel: String {
        let count = world.timelines?.count ?? 0
        return count == 1 ? "1 timeline" : "\(count) timelines"
    }
}
