import SwiftData
import SwiftUI

/// A character's, group's or faction's page: read as a wiki entry by default, with Edit in the
/// top right for the full sketch. Relationships are managed while reading.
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

/// View mode: header, the facts at a glance, the article of filled-in sketch sections, and
/// relationships.
private struct EntityReadView: View {
    let entity: Entity
    let layout: LayoutClass

    private var proseSections: [SketchSection] {
        EntitySketch.sections(for: entity.kind)
            .map { section in SketchSection(title: section.title, fields: section.fields.filter { !$0.isFact }) }
            .filter { section in section.fields.contains { !entity.detail($0).trimmed.isEmpty } }
    }

    private var facts: [InfoRow] {
        EntitySketch.sections(for: entity.kind)
            .flatMap(\.fields)
            .filter { $0.isFact && !entity.detail($0).trimmed.isEmpty }
            .map { InfoRow(label: $0.label, value: entity.detail($0)) }
    }

    var body: some View {
        WikiScaffold(layout: layout, contents: proseSections.map(\.title) + ["Relationships"]) {
            header
        } facts: {
            if !facts.isEmpty { OdinInfobox(title: EntitySketch.factsTitle, rows: facts) }
        } article: {
            if proseSections.isEmpty && entity.summary.isEmpty {
                Text("This \(entity.kind.title.lowercased()) has no sketch yet. Tap Edit to write one.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkGhost)
            }
            ForEach(proseSections) { section in
                WikiSection(title: section.title) { sectionBody(section) }
            }
        } related: {
            EntityTiesPanel(entity: entity)
                .id("Relationships")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 18) {
                OdinMonogram(name: entity.displayName, size: layout == .compact ? 76 : 96)
                WikiTitleBlock(name: entity.displayName, epithet: entity.epithet, tags: tags)
            }
            if !entity.summary.isEmpty {
                WikiProse(paragraphs: paragraphs(of: entity.summary))
            }
            OrnamentDivider()
        }
    }

    /// The kind, and for groups and factions what sort they are.
    private var tags: [String] {
        var tags = [entity.kind.title]
        if let type = EntitySketch.typeField(for: entity.kind) {
            let value = entity.detail(type).trimmed
            if !value.isEmpty { tags.append(value) }
        }
        return tags
    }

    /// A section's filled-in fields. A lone field needs no heading of its own.
    @ViewBuilder
    private func sectionBody(_ section: SketchSection) -> some View {
        let filled = section.fields.filter { !entity.detail($0).trimmed.isEmpty }
        VStack(alignment: .leading, spacing: 14) {
            ForEach(filled) { field in
                VStack(alignment: .leading, spacing: 6) {
                    if section.fields.count > 1 {
                        Text(field.label)
                            .odinEngraved(.odinSmallLabel, tracking: 1.5)
                            .foregroundStyle(Color.odinGold)
                    }
                    WikiProse(paragraphs: paragraphs(of: entity.detail(field)))
                }
            }
        }
    }

    private func paragraphs(of text: String) -> [String] {
        text.components(separatedBy: "\n").map(\.trimmed).filter { !$0.isEmpty }
    }
}

// MARK: - Editing

/// Edit mode: the name and summary, then every sketch field of the kind, section by section.
/// Changes save as you type.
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
            OdinField(label: entity.kind.epithetLabel) {
                TextField(entity.kind.epithetPrompt, text: $entity.epithet)
                    .odinTextInput()
            }
            OdinField(label: "In brief") {
                TextField(entity.kind.summaryPrompt, text: $entity.summary, axis: .vertical)
                    .lineLimit(3...8)
                    .odinTextInput()
            }
            ForEach(EntitySketch.sections(for: entity.kind)) { section in
                OdinSectionHeader(title: section.title)
                    .padding(.top, 8)
                ForEach(section.fields) { field in
                    OdinField(label: field.label) {
                        TextField(field.prompt, text: binding(for: field), axis: .vertical)
                            .lineLimit(field.isFact ? 1...3 : 3...12)
                            .odinTextInput()
                    }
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
            Text("Its relationships are removed too.")
        }
    }

    private func binding(for field: SketchField) -> Binding<String> {
        Binding(
            get: { entity.detail(field) },
            set: { entity.setDetail($0, for: field) }
        )
    }
}
