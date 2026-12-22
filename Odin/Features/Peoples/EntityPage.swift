import SwiftData
import SwiftUI

/// A character's, group's, faction's or location's page: read as a wiki entry by default, with
/// Edit in the top right for the name, basic facts and description. Relationships and nesting are
/// managed while reading. The description can mention events (`!`), locations (`#`) and
/// characters (`@`).
struct EntityScreen: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing: Bool
    @State private var descriptionSelection: TextSelection?
    /// What the description mentioned when editing began; nil when not editing.
    @State private var mentionsBeforeEditing: MentionSnapshot?

    init(entity: Entity, startsEditing: Bool = false) {
        self.entity = entity
        _isEditing = State(initialValue: startsEditing)
    }

    var body: some View {
        AdaptiveLayout { layout in
            if isEditing {
                ScrollView {
                    EntityEditor(entity: entity, descriptionSelection: $descriptionSelection, onDelete: delete)
                        .padding(OdinMetrics.screenPadding)
                        .odinReadableWidth(720)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { suggestions }
            } else {
                EntityReadView(entity: entity, layout: layout)
            }
        }
        .odinBackground()
        .navigationTitle(entity.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                OdinEditToggle(isEditing: $isEditing)
            }
        }
        .onAppear { if isEditing { beginEditing() } }
        .onChange(of: isEditing) { _, editing in
            editing ? beginEditing() : finishEditing()
        }
        .onDisappear(perform: finishEditing)
    }

    private var suggestions: some View {
        MentionSuggestions(
            text: Binding(get: { entity.summary }, set: { entity.summary = $0 }),
            selection: $descriptionSelection,
            world: entity.world,
            excluding: .entity(entity)
        )
    }

    private func beginEditing() {
        mentionsBeforeEditing = MentionSnapshot(of: entity.summary)
    }

    /// Settles the reference name (for kinds that can be mentioned) and creates newly mentioned
    /// characters once an edit ends. Runs once per edit.
    private func finishEditing() {
        descriptionSelection = nil
        guard let earlier = mentionsBeforeEditing else { return }
        mentionsBeforeEditing = nil
        guard !entity.isDeleted, let world = entity.world else { return }
        EntityReferences.commitName(of: entity)
        // A renamed entity renames its important dates' reference names, which lead with its name.
        (entity.importantDates ?? []).forEach(EventReferences.commitName)
        EntityReferences.createMentionedCharacters(in: entity.summary, newSince: earlier.names(.person), world: world, context: context)
    }

    private func delete() {
        dismiss()
        context.delete(entity)
    }
}

// MARK: - Reading

/// View mode: header, the basic facts at a glance (locations link to their pages), the
/// description with its mentions as links, then important dates, nesting, relationships, and for
/// a location who names it.
private struct EntityReadView: View {
    let entity: Entity
    let layout: LayoutClass

    @State private var opened: MentionTarget?

    private var facts: [InfoRow] {
        EntityBasics.fields(for: entity.kind).compactMap { field in
            if let location = entity.location(for: field) {
                return InfoRow(label: field.label, value: location.nameAndDescriptor, isLink: true)
            }
            let value = entity.value(of: field)
            return value.isEmpty ? nil : InfoRow(label: field.label, value: value)
        }
    }

    /// Opens the location a linked fact names.
    private func open(_ row: InfoRow) {
        let field = EntityBasics.fields(for: entity.kind).first { $0.label == row.label }
        opened = field.flatMap(entity.location(for:)).map(MentionTarget.entity)
    }

    var body: some View {
        WikiScaffold(layout: layout, contents: []) {
            header
        } facts: {
            if !facts.isEmpty { OdinInfobox(title: EntityBasics.title, rows: facts, onSelect: open) }
        } article: {
            description
        } related: {
            if entity.kind == .location { LocationMapsPanel(location: entity) }
            ImportantDatesPanel(entity: entity)
            if entity.kind.mentionKind != nil { MentionedInPanel(entity: entity) }
            EntityTiesPanel(entity: entity)
            if entity.kind == .location && !entity.namedHereBy.isEmpty { NamedHerePanel(location: entity) }
        }
        .mentionDestination($opened)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                OdinMonogram(name: entity.displayName, size: layout == .compact ? 76 : 96)
                WikiTitleBlock(name: entity.displayName, epithet: "", tags: tags)
            }
            OrnamentDivider()
        }
    }

    /// The kind, and what sort of thing it is if filled in.
    private var tags: [String] {
        [entity.kind.title, entity.leadDetail].filter { !$0.isEmpty }
    }

    @ViewBuilder
    private var description: some View {
        if entity.summary.trimmed.isEmpty {
            Text("No description yet. Tap Edit to write one.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkGhost)
        } else {
            MentionText(text: entity.summary, world: entity.world) { opened = $0 }
        }
    }
}

// MARK: - Editing

/// Edit mode: the name, the kind's few basic facts, and a large description. Changes save as you type.
private struct EntityEditor: View {
    @Bindable var entity: Entity
    /// The cursor in the description, watched by the screen for mentions.
    @Binding var descriptionSelection: TextSelection?
    let onDelete: () -> Void

    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            nameField
            ForEach(EntityBasics.fields(for: entity.kind)) { field in
                if field.isLocation {
                    LocationField(entity: entity, field: field)
                } else {
                    OdinField(label: field.label) {
                        TextField(field.prompt, text: binding(for: field))
                            .odinTextInput()
                    }
                }
            }
            OdinField(label: "Description") {
                TextField(
                    entity.kind.descriptionPrompt + ". Type ! to link an event, # a location, @ a person, group or faction.",
                    text: $entity.summary,
                    selection: $descriptionSelection,
                    axis: .vertical
                )
                .lineLimit(10...30)
                .odinTextInput { focused in
                    if !focused { descriptionSelection = nil }
                }
            }
            Button("Delete \(entity.kind.title)", role: .destructive) { isConfirmingDelete = true }
                .font(.odinLabel)
                .foregroundStyle(Color.odinEmber)
                .padding(.top, 8)
        }
        .confirmationDialog("Delete \(entity.displayName)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete \(entity.kind.title)", role: .destructive, action: onDelete)
        } message: {
            Text(entity.kind.deleteNote)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            OdinField(label: "Name") {
                TextField(entity.kind.untitledName.capitalized, text: $entity.name)
                    .font(.odinHeadline)
                    .odinTextInput()
            }
            referenceHint
        }
    }

    /// For kinds that can be mentioned: the name descriptions and accounts use to link here, as it
    /// will be once editing ends.
    @ViewBuilder
    private var referenceHint: some View {
        if let mentionKind = entity.kind.mentionKind, let world = entity.world {
            let name = EntityReferences.prospectiveName(for: entity, in: world)
            if !name.isEmpty {
                Text("Link to \(entity.kind == .character ? "them" : "it") from any description or account with \(String(mentionKind.sigil) + name)")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
        }
    }

    private func binding(for field: BasicField) -> Binding<String> {
        Binding(
            get: { entity.detail(field) },
            set: { entity.setDetail($0, for: field) }
        )
    }
}
