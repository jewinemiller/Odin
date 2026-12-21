import SwiftData
import SwiftUI

/// Opens the list of one kind of entity in a world.
struct EntityListRoute: Hashable {
    let world: World
    let kind: EntityKind
}

/// Opens an entity's page, optionally straight into editing (as a new one does).
struct EntityRoute: Hashable {
    let entity: Entity
    var startsEditing = false
}

/// A world's characters, groups, factions or locations. Factions and locations are shown as an
/// outline of what is part of
/// what; a faction within several others appears under each.
struct EntityListView: View {
    let world: World
    let kind: EntityKind

    @Environment(\.modelContext) private var context
    @State private var newEntity: EntityRoute?
    @State private var pendingDelete: Entity?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
                content
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth(900)
        }
        .odinBackground()
        .navigationTitle(kind.pluralTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New \(kind.title)", systemImage: "plus", action: create)
            }
        }
        .navigationDestination(item: $newEntity) { EntityScreen(entity: $0.entity, startsEditing: $0.startsEditing) }
        .confirmationDialog(
            "Delete \(pendingDelete?.displayName ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete \(kind.title)", role: .destructive) {
                if let pendingDelete { context.delete(pendingDelete) }
                pendingDelete = nil
            }
        } message: {
            Text(kind.deleteNote)
        }
    }

    @ViewBuilder
    private var content: some View {
        let entities = world.entities(of: kind)
        if entities.isEmpty {
            OdinEmptyState(
                title: "No \(kind.pluralTitle.lowercased()) yet",
                message: kind.blurb,
                actionTitle: "Create a \(kind.title)",
                action: create
            )
        } else if kind.listsAsOutline {
            NestedOutline(kind: kind, entities: entities, onDelete: { pendingDelete = $0 })
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16)], spacing: 16) {
                ForEach(entities) { entity in
                    NavigationLink(value: EntityRoute(entity: entity)) { EntityCard(entity: entity) }
                        .buttonStyle(.plain)
                        .contextMenu { deleteButton(entity) }
                }
            }
        }
    }

    private func deleteButton(_ entity: Entity) -> some View {
        Button("Delete \(kind.title)", systemImage: "trash", role: .destructive) { pendingDelete = entity }
    }

    /// Makes a blank entity and opens it for editing.
    private func create() {
        let entity = Entity(kind: kind)
        context.insert(entity)
        entity.world = world
        newEntity = EntityRoute(entity: entity, startsEditing: true)
    }
}

// MARK: - Card

/// An entity at a glance: monogram, name, what it is, and the start of its description.
struct EntityCard: View {
    let entity: Entity

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            OdinMonogram(name: entity.displayName, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(entity.displayName)
                    .font(.odinHeadline)
                    .foregroundStyle(entity.name.trimmed.isEmpty ? Color.odinInkGhost : Color.odinInk)
                Text(entity.descriptor)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinGold)
                if !entity.summary.trimmed.isEmpty {
                    Text(References.plainText(entity.summary, in: entity.world).split(whereSeparator: \.isNewline).joined(separator: " "))
                        .font(.odinCaption)
                        .foregroundStyle(Color.odinInkFaded)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .odinCard(padding: 16)
    }
}

// MARK: - Nested outline

/// Factions or locations nested under the ones they are part of (a hideout under its church, under
/// its city), each top-level one in its own card.
private struct NestedOutline: View {
    let kind: EntityKind
    let entities: [Entity]
    let onDelete: (Entity) -> Void

    /// One appearance of an entity in the outline. One within several others appears once under
    /// each, so its id is the path to it.
    private struct Line: Identifiable {
        let entity: Entity
        let depth: Int
        let id: String
    }

    var body: some View {
        ForEach(trees, id: \.first?.id) { lines in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines) { line in
                    NavigationLink(value: EntityRoute(entity: line.entity)) { row(line) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete \(kind.title)", systemImage: "trash", role: .destructive) { onDelete(line.entity) }
                        }
                    if line.id != lines.last?.id { OdinHairline().padding(.leading, indent(line.depth)) }
                }
            }
            .odinCard(padding: 16)
        }
    }

    private func row(_ line: Line) -> some View {
        HStack(spacing: 12) {
            if line.depth > 0 {
                Image(systemName: "arrow.turn.down.right")
                    .font(.caption)
                    .foregroundStyle(Color.odinGold)
            }
            OdinMonogram(name: line.entity.displayName, size: line.depth == 0 ? 44 : 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(line.entity.displayName)
                    .font(line.depth == 0 ? .odinHeadline : .odinBody)
                    .foregroundStyle(Color.odinInk)
                Text(line.entity.descriptor)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinGold)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
        .padding(.vertical, 8)
        .padding(.leading, indent(line.depth))
        .contentShape(.rect)
    }

    private func indent(_ depth: Int) -> CGFloat { CGFloat(max(depth - 1, 0)) * 22 }

    /// Each top-level entity with everything within it, depth first. Any caught in a loop (which
    /// nesting prevents, but sync could produce) still appear, as their own roots.
    private var trees: [[Line]] {
        let roots = entities.filter { entity in !entity.containers.contains { $0.kind == kind } }
        var seen: Set<UUID> = []
        var trees = roots.map { lines(from: $0, seen: &seen) }
        for entity in entities where !seen.contains(entity.id) {
            trees.append(lines(from: entity, seen: &seen))
        }
        return trees
    }

    private func lines(from root: Entity, seen: inout Set<UUID>) -> [Line] {
        var result: [Line] = []
        var stack: [(Entity, Int, [UUID])] = [(root, 0, [])]
        while let (entity, depth, path) = stack.popLast() {
            seen.insert(entity.id)
            let pathHere = path + [entity.id]
            result.append(Line(entity: entity, depth: depth, id: pathHere.map(\.uuidString).joined(separator: "/")))
            let children = entity.parts
                .filter { $0.kind == kind && !pathHere.contains($0.id) }
                .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedDescending }
            stack.append(contentsOf: children.map { ($0, depth + 1, pathHere) })
        }
        return result
    }
}

// MARK: - World section

/// A section of the world page with a tile for each of `kinds`, opening its list.
struct EntityKindsSection: View {
    let world: World
    let title: String
    let kinds: [EntityKind]

    var body: some View {
        OdinSectionHeader(title: title)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(kinds) { kind in
                NavigationLink(value: EntityListRoute(world: world, kind: kind)) { tile(kind) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func tile(_ kind: EntityKind) -> some View {
        let count = world.entities(of: kind).count
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: kind.systemImage)
                    .foregroundStyle(Color.odinGold)
                Text(kind.pluralTitle)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Spacer(minLength: 0)
                Text("\(count)")
                    .font(.odinLabel)
                    .foregroundStyle(Color.odinForest)
            }
            Text(kind.blurb)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(2, reservesSpace: true)
        }
        .odinCard(padding: 16)
    }
}
