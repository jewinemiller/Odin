import SwiftData
import SwiftUI

/// A single world: its name and description over a grid of icons, one for each part of it.
struct WorldDetailView: View {
    let world: World

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditingWorld = false
    @State private var isConfirmingDelete = false

    var body: some View {
        OdinListPage(title: world.name) {
            header
            OrnamentDivider()
            WorldSectionGrid(world: world)
        }
        .toolbar { toolbar }
        .sheet(isPresented: $isEditingWorld) { editWorldSheet }
        .confirmationDialog("Delete \(world.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete World", role: .destructive) { deleteWorld() }
        } message: {
            Text("This deletes the world and everything in it: timelines, events, calendars, characters, groups, factions, locations and maps.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 18) {
            OdinMonogram(name: world.name, size: 60)
            VStack(alignment: .leading, spacing: 6) {
                Text(world.name)
                    .font(.odinPageTitle)
                    .foregroundStyle(Color.odinInk)
                if !world.summary.isEmpty {
                    Text(world.summary)
                        .font(.odinBody)
                        .foregroundStyle(Color.odinInkFaded)
                        .lineLimit(3)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu("World", systemImage: "ellipsis") {
                Button("Edit World", systemImage: "pencil") { isEditingWorld = true }
                Divider()
                Button("Delete World", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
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
