import SwiftData
import SwiftUI

/// An entity's relationships, one panel per family of tie (Family, Bonds, Allegiance, Diplomacy,
/// Associations), with a button to add more. Usable while reading the page.
struct EntityTiesPanel: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @State private var isAdding = false
    @State private var editingTie: Tie?

    var body: some View {
        VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
            let ties = entity.ties.filter { $0.counterpart(of: entity) != nil }
            if ties.isEmpty {
                OdinPanel(title: "Relationships") {
                    Text("No relationships yet. Tie this \(entity.kind.title.lowercased()) to kin, allies, rivals, groups or factions.")
                        .font(.odinCaption)
                        .foregroundStyle(Color.odinInkFaded)
                }
            }
            ForEach(TieCategory.allCases, id: \.self) { category in
                let inCategory = ties.filter { $0.kind.category == category }
                if !inCategory.isEmpty { panel(category, ties: inCategory) }
            }
            Button("Add a Relationship") { isAdding = true }
                .buttonStyle(.odinSecondary)
        }
        .sheet(isPresented: $isAdding) { AddTieSheet(entity: entity) }
        .sheet(item: $editingTie) { tie in
            if let other = tie.counterpart(of: entity) {
                NavigationStack { TieForm(entity: entity, other: other, existing: tie) }
            }
        }
    }

    /// A category's ties, gathered under how each reads from this entity ("Child of", "Members").
    private func panel(_ category: TieCategory, ties: [Tie]) -> some View {
        let roles = TieRole.ordered(ties.map { $0.role(seenFrom: entity) })
        return OdinPanel(title: category.rawValue) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(roles) { role in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(role.heading)
                            .odinEngraved(.odinSmallLabel, tracking: 1.5)
                            .foregroundStyle(Color.odinGold)
                        ForEach(ties.filter { $0.role(seenFrom: entity) == role }) { tie in
                            if let other = tie.counterpart(of: entity) {
                                NavigationLink(value: EntityRoute(entity: other)) { TieRow(tie: tie, other: other) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("Edit Relationship", systemImage: "pencil") { editingTie = tie }
                                        Button("Remove Relationship", systemImage: "trash", role: .destructive) {
                                            context.delete(tie)
                                        }
                                    }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct TieRow: View {
    let tie: Tie
    let other: Entity

    var body: some View {
        HStack(spacing: 12) {
            OdinMonogram(name: other.displayName, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(other.displayName)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Text(subtitle)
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

    /// The tie's note if it has one, else what the other entity is; plus what it is part of, so
    /// nesting reads at a glance ("Duchy · within the Kingdom of Arn").
    private var subtitle: String {
        var parts = [tie.note.trimmed.isEmpty ? other.descriptor : tie.note]
        let containers = other.containers.map(\.displayName)
        if !containers.isEmpty { parts.append("within " + containers.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

extension TieRole {
    /// What a list of ties in this role is headed: the phrase, except "Members" for a group's members.
    var heading: String {
        kind == .memberOf && !isForward ? "Members" : phrase
    }

    /// The distinct roles, in the order the kinds are declared.
    static func ordered(_ roles: [TieRole]) -> [TieRole] {
        let unique = Array(Set(roles))
        return unique.sorted { lhs, rhs in
            let left = TieKind.allCases.firstIndex(of: lhs.kind) ?? 0
            let right = TieKind.allCases.firstIndex(of: rhs.kind) ?? 0
            return (left, lhs.isForward ? 0 : 1) < (right, rhs.isForward ? 0 : 1)
        }
    }
}

// MARK: - Adding

/// Picks who or what to tie to (anyone in the world, or someone new), then how they are tied.
private struct AddTieSheet: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Entity] = []
    @State private var query = ""
    @State private var filter: EntityKind?

    private var candidates: [Entity] {
        let search = query.trimmed.lowercased()
        return (entity.world?.entities ?? [])
            .filter { other in
                other != entity
                    && (filter == nil || other.kind == filter)
                    && (search.isEmpty || other.displayName.lowercased().contains(search) || other.leadDetail.lowercased().contains(search))
            }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    OdinField(label: "Search") {
                        TextField("Name", text: $query)
                            .odinTextInput()
                    }
                    Picker("Kind", selection: $filter) {
                        Text("All").tag(EntityKind?.none)
                        ForEach(EntityKind.allCases) { Text($0.pluralTitle).tag(Optional($0)) }
                    }
                    .pickerStyle(.segmented)
                    createButtons
                    results
                }
                .padding(OdinMetrics.screenPadding)
                .odinReadableWidth(560)
            }
            .odinBackground()
            .navigationTitle("Add a Relationship")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(for: Entity.self) { other in
                TieForm(entity: entity, other: other, existing: nil) { dismiss() }
            }
        }
    }

    /// Offers to create the searched-for name as a new entity, for each kind in the filter.
    @ViewBuilder
    private var createButtons: some View {
        let name = query.trimmed
        let exists = candidates.contains { $0.displayName.lowercased() == name.lowercased() }
        if !name.isEmpty && !exists {
            FlowLayout(spacing: 8) {
                ForEach(filter.map { [$0] } ?? EntityKind.allCases) { kind in
                    Button { create(kind, named: name) } label: {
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
            Text("No one else here yet. Type a name to create someone new.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        VStack(spacing: 0) {
            ForEach(others) { other in
                Button { path.append(other) } label: {
                    HStack(spacing: 12) {
                        OdinMonogram(name: other.displayName, size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(other.displayName)
                                .font(.odinHeadline)
                                .foregroundStyle(Color.odinInk)
                            Text("\(other.kind.title) · \(other.descriptor)")
                                .font(.odinCaption)
                                .foregroundStyle(Color.odinInkFaded)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(Color.odinInkGhost)
                    }
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                OdinHairline()
            }
        }
    }

    private func create(_ kind: EntityKind, named name: String) {
        let other = Entity(kind: kind, name: name)
        context.insert(other)
        other.world = entity.world
        path.append(other)
    }
}

// MARK: - Choosing the tie

/// Chooses how `entity` is tied to `other` (only the kinds that fit the two), with a note.
/// Edits `existing` when given, else adds a new tie.
private struct TieForm: View {
    let entity: Entity
    let other: Entity
    let existing: Tie?
    var onFinish: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var role: TieRole?
    @State private var note: String

    init(entity: Entity, other: Entity, existing: Tie?, onFinish: (() -> Void)? = nil) {
        self.entity = entity
        self.other = other
        self.existing = existing
        self.onFinish = onFinish
        _role = State(initialValue: existing?.role(seenFrom: entity))
        _note = State(initialValue: existing?.note ?? "")
    }

    private var options: [TieRole] {
        TieRole.options(from: entity.kind, to: other.kind).filter {
            $0 == existing?.role(seenFrom: entity) || entity.canTie(to: other, as: $0, replacing: existing)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(sentence)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInk)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(TieCategory.allCases, id: \.self) { category in
                    let inCategory = options.filter { $0.kind.category == category }
                    if !inCategory.isEmpty { optionGroup(category, roles: inCategory) }
                }
                OdinField(label: "Note") {
                    TextField(notePrompt, text: $note, axis: .vertical)
                        .lineLimit(1...4)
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
                    .disabled(role == nil)
            }
        }
    }

    /// e.g. "Aragorn · Child of · Arathorn".
    private var sentence: String {
        guard let role else { return "How is \(entity.displayName) tied to \(other.displayName)?" }
        return "\(entity.displayName) · \(role.phrase) · \(other.displayName)"
    }

    private var notePrompt: String {
        switch role?.kind.category {
        case .family: "Second cousin, adopted, estranged…"
        case .allegiance: "Captain, founder, since 1066 CE…"
        case .diplomacy: "Since the Treaty of Vel, uneasy…"
        default: "A detail of how they're tied"
        }
    }

    private func optionGroup(_ category: TieCategory, roles: [TieRole]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.rawValue)
                .odinEngraved(.odinSmallLabel, tracking: 1.5)
                .foregroundStyle(Color.odinInkFaded)
            FlowLayout(spacing: 8) {
                ForEach(roles) { option in
                    Button { role = option } label: { optionChip(option) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func optionChip(_ option: TieRole) -> some View {
        let isChosen = option == role
        return Text(option.phrase)
            .font(.odinChip)
            .foregroundStyle(isChosen ? Color.odinVellum : Color.odinForest)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isChosen ? Color.odinForest : Color.odinVellum, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.odinGold.opacity(isChosen ? 0.9 : 0.5), lineWidth: 0.75))
    }

    private func save() {
        guard let role else { return }
        let tie = existing ?? Tie(kind: role.kind)
        if existing == nil { context.insert(tie) }
        entity.attach(tie, to: other, as: role)
        tie.note = note.trimmed
        if let onFinish { onFinish() } else { dismiss() }
    }
}
