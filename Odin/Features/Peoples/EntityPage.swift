import SwiftData
import SwiftUI

/// A character's, group's or faction's page: read as a wiki entry by default, with Edit in the
/// top right for the name, basic facts and description. Relationships are managed while reading.
struct EntityScreen: View {
    let entity: Entity

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing: Bool

    init(entity: Entity, startsEditing: Bool = false) {
        self.entity = entity
        _isEditing = State(initialValue: startsEditing)
    }

    var body: some View {
        AdaptiveLayout { layout in
            if isEditing {
                ScrollView {
                    EntityEditor(entity: entity, onDelete: delete)
                        .padding(OdinMetrics.screenPadding)
                        .odinReadableWidth(720)
                }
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
    }

    private func delete() {
        dismiss()
        context.delete(entity)
    }
}

// MARK: - Reading

/// View mode: header, the basic facts at a glance, the description, and links (for kinds that
/// have them).
private struct EntityReadView: View {
    let entity: Entity
    let layout: LayoutClass

    private var facts: [InfoRow] {
        EntityBasics.fields(for: entity.kind)
            .filter { !entity.detail($0).trimmed.isEmpty }
            .map { InfoRow(label: $0.label, value: entity.detail($0)) }
    }

    var body: some View {
        WikiScaffold(layout: layout, contents: [], showsSide: !facts.isEmpty || entity.kind.hasRelationships) {
            header
        } facts: {
            if !facts.isEmpty { OdinInfobox(title: EntityBasics.title, rows: facts) }
        } article: {
            description
        } related: {
            if entity.kind.hasRelationships { EntityTiesPanel(entity: entity) }
        }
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
        let paragraphs = entity.summary.components(separatedBy: "\n").map(\.trimmed).filter { !$0.isEmpty }
        if paragraphs.isEmpty {
            Text("No description yet. Tap Edit to write one.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkGhost)
        } else {
            WikiProse(paragraphs: paragraphs)
        }
    }
}

// MARK: - Editing

/// Edit mode: the name, the kind's few basic facts, and a large description. Changes save as you type.
private struct EntityEditor: View {
    @Bindable var entity: Entity
    let onDelete: () -> Void

    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            OdinField(label: "Name") {
                TextField(entity.kind.untitledName.capitalized, text: $entity.name)
                    .font(.odinHeadline)
                    .odinTextInput()
            }
            ForEach(EntityBasics.fields(for: entity.kind)) { field in
                OdinField(label: field.label) {
                    TextField(field.prompt, text: binding(for: field))
                        .odinTextInput()
                }
            }
            OdinField(label: "Description") {
                TextField(entity.kind.descriptionPrompt, text: $entity.summary, axis: .vertical)
                    .lineLimit(10...30)
                    .odinTextInput()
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

    private func binding(for field: BasicField) -> Binding<String> {
        Binding(
            get: { entity.detail(field) },
            set: { entity.setDetail($0, for: field) }
        )
    }
}
