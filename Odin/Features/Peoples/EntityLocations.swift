import SwiftData
import SwiftUI

/// A basic field naming a location (a character's Home, a faction's Seat). While editing it, the
/// world's matching locations show beneath it: tap one to link it. Any other name links to the
/// location of that name when editing ends, creating an empty one if there's none.
struct LocationField: View {
    let entity: Entity
    let field: BasicField

    @Environment(\.modelContext) private var context
    @State private var text: String
    @State private var isFocused = false

    private static let suggestionLimit = 8

    init(entity: Entity, field: BasicField) {
        self.entity = entity
        self.field = field
        _text = State(initialValue: entity.value(of: field))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            OdinField(label: field.label) {
                HStack(spacing: 8) {
                    Image(systemName: EntityKind.location.systemImage)
                        .font(.footnote)
                        .foregroundStyle(Color.odinGold)
                    TextField(field.prompt, text: $text)
                        .odinTextInput(onFocusChange: focusChanged)
                }
            }
            if isFocused { suggestions }
        }
        .onDisappear(perform: commit)
    }

    /// Matching locations, and the typed name as a new one when no location has it.
    private var suggestions: some View {
        let query = text.trimmed
        let matches = locations(matching: query)
        let isNew = !query.isEmpty && entity.world?.location(named: query) == nil
        return FlowLayout(spacing: 8) {
            ForEach(matches) { location in
                Button { choose(location) } label: {
                    OdinChip(text: location.nameAndDescriptor, systemImage: EntityKind.location.systemImage)
                }
                .buttonStyle(.plain)
            }
            if isNew {
                Button(action: dismissKeyboard) {
                    OdinChip(text: "New location: \(query)", systemImage: "plus", isAddButton: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func locations(matching query: String) -> [Entity] {
        let all = entity.world?.entities(of: .location) ?? []
        let matches = query.isEmpty ? all : all.filter { $0.displayName.localizedCaseInsensitiveContains(query) }
        return Array(matches.prefix(Self.suggestionLimit))
    }

    private func focusChanged(_ focused: Bool) {
        isFocused = focused
        if !focused { commit() }
    }

    private func choose(_ location: Entity) {
        entity.setLocation(location, for: field, in: context)
        text = location.displayName
        dismissKeyboard()
    }

    /// Links the typed name (or clears the field when empty), then shows the linked name as stored.
    private func commit() {
        guard !entity.isDeleted, entity.modelContext != nil else { return }
        entity.setLocation(named: text, for: field, in: context)
        text = entity.value(of: field)
    }
}

/// On a location's page: the characters, groups and factions whose location fields name it.
struct NamedHerePanel: View {
    let location: Entity

    var body: some View {
        OdinPanel(title: "Named Here") {
            ForEach(location.namedHereBy, id: \.entity.id) { named in
                NavigationLink(value: EntityRoute(entity: named.entity)) {
                    EntityRow(entity: named.entity, subtitle: subtitle(named))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// "Home · Character".
    private func subtitle(_ named: (entity: Entity, label: String)) -> Text {
        Text("\(Text(named.label).foregroundStyle(Color.odinGold)) · \(named.entity.kind.title)")
    }
}
