import SwiftData
import SwiftUI

/// An entity's links, managed while reading: for groups and factions, what they are part of and
/// what they include; then relationships in the user's own words.
struct EntityTiesPanel: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @State private var isAddingRelationship = false
    @State private var isPlacing = false
    @State private var editingTie: Tie?

    var body: some View {
        VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
            if entity.kind != .character { nesting }
            relationships
        }
        .sheet(isPresented: $isAddingRelationship) { AddRelationshipSheet(entity: entity) }
        .sheet(isPresented: $isPlacing) { PlaceWithinSheet(entity: entity) }
        .sheet(item: $editingTie) { tie in
            if let other = tie.counterpart(of: entity) {
                NavigationStack { RelationshipForm(entity: entity, other: .existing(other), existing: tie) }
            }
        }
    }

    // MARK: Relationships

    private var relationships: some View {
        VStack(alignment: .leading, spacing: 12) {
            OdinPanel(title: "Relationships") {
                let ties = entity.relationships
                if ties.isEmpty {
                    emptyNote("No relationships yet.")
                }
                ForEach(ties) { tie in
                    if let other = tie.counterpart(of: entity) {
                        link(to: other, subtitle: relationshipSubtitle(tie, other: other)) {
                            Button("Edit Relationship", systemImage: "pencil") { editingTie = tie }
                            Button("Remove Relationship", systemImage: "trash", role: .destructive) { context.delete(tie) }
                        }
                    }
                }
            }
            Button("Add a Relationship") { isAddingRelationship = true }
                .buttonStyle(.odinSecondary)
        }
    }

    /// "Father · Human": what the other is to this entity, in gold, then what the other is.
    private func relationshipSubtitle(_ tie: Tie, other: Entity) -> Text {
        let label = tie.label(seenFrom: entity).trimmed
        guard !label.isEmpty else { return Text(other.descriptor) }
        return Text("\(Text(label).foregroundStyle(Color.odinGold)) · \(other.descriptor)")
    }

    // MARK: Nesting

    private var nesting: some View {
        VStack(alignment: .leading, spacing: 12) {
            OdinPanel(title: "Part Of") {
                let containers = entity.containers
                let parts = entity.parts
                if containers.isEmpty && parts.isEmpty {
                    emptyNote("Not part of any group or faction yet.")
                }
                ForEach(containers) { container in
                    link(to: container, subtitle: Text(container.descriptor)) {
                        Button("Remove from \(container.displayName)", systemImage: "trash", role: .destructive) {
                            if let tie = entity.nestingTie(within: container) { context.delete(tie) }
                        }
                    }
                }
                if !parts.isEmpty {
                    Text("Includes")
                        .odinEngraved(.odinSmallLabel, tracking: 1.5)
                        .foregroundStyle(Color.odinGold)
                        .padding(.top, containers.isEmpty ? 0 : 6)
                }
                ForEach(parts) { part in
                    link(to: part, subtitle: Text(part.descriptor)) {
                        Button("Remove \(part.displayName)", systemImage: "trash", role: .destructive) {
                            if let tie = part.nestingTie(within: entity) { context.delete(tie) }
                        }
                    }
                }
            }
            Button("Place Within…") { isPlacing = true }
                .buttonStyle(.odinSecondary)
        }
    }

    // MARK: Rows

    private func link<Menu: View>(to other: Entity, subtitle: Text, @ViewBuilder menu: () -> Menu) -> some View {
        NavigationLink(value: EntityRoute(entity: other)) { EntityRow(entity: other, subtitle: subtitle) }
            .buttonStyle(.plain)
            .contextMenu { menu() }
    }

    private func emptyNote(_ text: String) -> some View {
        Text(text)
            .font(.odinCaption)
            .foregroundStyle(Color.odinInkFaded)
    }
}

/// An entity in a list: monogram, name, a line about it, and a chevron.
private struct EntityRow: View {
    let entity: Entity
    let subtitle: Text

    var body: some View {
        HStack(spacing: 12) {
            OdinMonogram(name: entity.displayName, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(entity.displayName)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                subtitle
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
}

// MARK: - Choosing an entity

/// Someone already in the world, or someone new to create by name once the choice is saved (so
/// backing out creates no one).
enum EntityChoice: Hashable {
    case existing(Entity)
    case new(EntityKind, String)

    var displayName: String {
        switch self {
        case .existing(let entity): entity.displayName
        case .new(_, let name): name
        }
    }

    /// The chosen entity, created in `world` if it's new.
    func resolve(in world: World?, context: ModelContext) -> Entity {
        switch self {
        case .existing(let entity):
            return entity
        case .new(let kind, let name):
            let entity = Entity(kind: kind, name: name)
            context.insert(entity)
            entity.world = world
            return entity
        }
    }
}

/// Search the world for an entity of the given kinds, or name a new one.
private struct EntityPicker: View {
    let world: World?
    let kinds: [EntityKind]
    let isAllowed: (Entity) -> Bool
    let emptyMessage: String
    let onPick: (EntityChoice) -> Void

    @State private var query = ""
    @State private var filter: EntityKind?

    private var candidates: [Entity] {
        let search = query.trimmed.lowercased()
        return (world?.entities ?? [])
            .filter { other in
                kinds.contains(other.kind)
                    && (filter == nil || other.kind == filter)
                    && (search.isEmpty || other.displayName.lowercased().contains(search) || other.leadDetail.lowercased().contains(search))
                    && isAllowed(other)
            }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                OdinField(label: "Search") {
                    TextField("Name", text: $query)
                        .odinTextInput()
                }
                if kinds.count > 1 { kindFilter }
                createButtons
                results
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth(560)
        }
        .odinBackground()
    }

    private var kindFilter: some View {
        Picker("Kind", selection: $filter) {
            Text("All").tag(EntityKind?.none)
            ForEach(kinds) { Text($0.pluralTitle).tag(Optional($0)) }
        }
        .pickerStyle(.segmented)
    }

    /// Offers the searched-for name as someone new, for each kind in the filter.
    @ViewBuilder
    private var createButtons: some View {
        let name = query.trimmed
        let exists = candidates.contains { $0.displayName.lowercased() == name.lowercased() }
        if !name.isEmpty && !exists {
            FlowLayout(spacing: 8) {
                ForEach(filter.map { [$0] } ?? kinds) { kind in
                    Button { onPick(.new(kind, name)) } label: {
                        OdinChip(text: "New \(kind.title.lowercased()): \(name)", systemImage: "plus", isAddButton: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        let others = candidates
        if others.isEmpty && query.trimmed.isEmpty {
            Text(emptyMessage)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        VStack(spacing: 0) {
            ForEach(others) { other in
                Button { onPick(.existing(other)) } label: {
                    EntityRow(entity: other, subtitle: Text("\(other.kind.title) · \(other.descriptor)"))
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                OdinHairline()
            }
        }
    }
}

// MARK: - Adding a relationship

/// Picks who or what to relate to (anyone in the world, or someone new), then how.
private struct AddRelationshipSheet: View {
    let entity: Entity

    @Environment(\.dismiss) private var dismiss
    @State private var path: [EntityChoice] = []

    var body: some View {
        NavigationStack(path: $path) {
            EntityPicker(
                world: entity.world,
                kinds: EntityKind.allCases,
                isAllowed: { $0 != entity },
                emptyMessage: "No one else here yet. Type a name to create someone new.",
                onPick: { path.append($0) }
            )
            .navigationTitle("Add a Relationship")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(for: EntityChoice.self) { other in
                RelationshipForm(entity: entity, other: other, existing: nil) { dismiss() }
            }
        }
    }
}

/// Says in the user's own words what `other` is to `entity`, and what `entity` is to `other`
/// (empty when the same). Edits `existing` when given, else adds a new relationship.
private struct RelationshipForm: View {
    let entity: Entity
    let other: EntityChoice
    let existing: Tie?
    var onFinish: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var otherIs: String
    @State private var entityIs: String

    init(entity: Entity, other: EntityChoice, existing: Tie?, onFinish: (() -> Void)? = nil) {
        self.entity = entity
        self.other = other
        self.existing = existing
        self.onFinish = onFinish
        let forward = existing?.label(seenFrom: entity) ?? ""
        var reverse = ""
        if let existing, case .existing(let otherEntity) = other {
            reverse = existing.label(seenFrom: otherEntity)
        }
        _otherIs = State(initialValue: forward)
        _entityIs = State(initialValue: reverse == forward ? "" : reverse)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                OdinField(label: "\(other.displayName) is \(entity.displayName)'s…") {
                    TextField("Father, sworn enemy, liege, rival…", text: $otherIs)
                        .odinTextInput()
                }
                OdinField(label: "\(entity.displayName) is \(other.displayName)'s…") {
                    TextField("Daughter, vassal… or leave empty if the same", text: $entityIs)
                        .odinTextInput()
                }
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth(560)
        }
        .odinBackground()
        .navigationTitle(existing == nil ? other.displayName : "Edit Relationship")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if existing != nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(existing == nil ? "Add" : "Save", action: save)
                    .disabled(otherIs.trimmed.isEmpty)
            }
        }
    }

    private func save() {
        let otherEntity = other.resolve(in: entity.world, context: context)
        if let existing {
            existing.describe(from: entity, to: otherEntity, otherIs: otherIs, entityIs: entityIs)
        } else {
            entity.relate(to: otherEntity, otherIs: otherIs, selfIs: entityIs, in: context)
        }
        if let onFinish { onFinish() } else { dismiss() }
    }
}

// MARK: - Nesting

/// Places a group or faction within another (or within a new one).
private struct PlaceWithinSheet: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EntityPicker(
                world: entity.world,
                kinds: [.group, .faction],
                isAllowed: { entity.canNest(within: $0) },
                emptyMessage: "Nothing to place \(entity.displayName) within yet. Type a name to create it.",
                onPick: place
            )
            .navigationTitle("Place Within")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func place(_ choice: EntityChoice) {
        let container = choice.resolve(in: entity.world, context: context)
        entity.nest(within: container, in: context)
        dismiss()
    }
}
