import Foundation
import SwiftData

/// The kinds of being or body a world is peopled with. All are `Entity`s, so any of them can be
/// tied to any other (see `Tie`).
enum EntityKind: String, CaseIterable, Identifiable {
    case character
    case group
    case faction

    var id: String { rawValue }

    var title: String {
        switch self {
        case .character: "Character"
        case .group: "Group"
        case .faction: "Faction"
        }
    }

    var pluralTitle: String { title + "s" }

    var systemImage: String {
        switch self {
        case .character: "person"
        case .group: "person.3"
        case .faction: "flag"
        }
    }

    /// What the kind covers, for the world's page.
    var blurb: String {
        switch self {
        case .character: "The people of the world."
        case .group: "Guilds, fellowships, orders and adventuring parties."
        case .faction: "Realms and powers, from empires and coalitions to street gangs."
        }
    }

    var untitledName: String { "Unnamed \(title.lowercased())" }

    var descriptionPrompt: String {
        switch self {
        case .character: "Who they are, how they look, what they want: anything worth remembering"
        case .group: "What this group is, who belongs and what it does: anything worth remembering"
        case .faction: "What this faction is, what it holds and what it wants: anything worth remembering"
        }
    }
}

/// A character, group or faction in a world: a name, a few basic facts (`EntityBasics`, stored by
/// key) and a free-text description.
@Model
final class Entity {
    var id: UUID = UUID()
    /// `EntityKind` raw value.
    var kindRaw: String = EntityKind.character.rawValue
    var name: String = ""
    /// Legacy: no longer shown. `foldRetiredDetails` moves it into the description.
    var epithet: String = ""
    /// The description: everything about this entity, in free text. Its start shows on cards.
    var summary: String = ""
    /// Basic field values by key, as JSON. Kept as text so new fields need no change to the store.
    var detailsJSON: String = "{}"
    var createdAt: Date = Date()

    var world: World?

    /// Ties in which this entity is the source or the target. Use `ties` for both.
    @Relationship(deleteRule: .cascade, inverse: \Tie.source)
    var outgoingTies: [Tie]? = []
    @Relationship(deleteRule: .cascade, inverse: \Tie.target)
    var incomingTies: [Tie]? = []

    init(kind: EntityKind, name: String = "") {
        self.kindRaw = kind.rawValue
        self.name = name
    }

    var kind: EntityKind {
        get { EntityKind(rawValue: kindRaw) ?? .character }
        set { kindRaw = newValue.rawValue }
    }

    var displayName: String {
        name.trimmed.isEmpty ? kind.untitledName : name
    }

    // MARK: Basic fields

    var details: [String: String] {
        get {
            (try? JSONDecoder().decode([String: String].self, from: Data(detailsJSON.utf8))) ?? [:]
        }
        set {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let cleaned = newValue.filter { !$0.value.trimmed.isEmpty }
            guard let data = try? encoder.encode(cleaned), let json = String(data: data, encoding: .utf8) else { return }
            if json != detailsJSON { detailsJSON = json }
        }
    }

    func detail(_ field: BasicField) -> String {
        details[field.key] ?? ""
    }

    func setDetail(_ value: String, for field: BasicField) {
        var all = details
        all[field.key] = value
        details = all
    }

    /// What sort of thing this is (folk, or kind of group or faction), if filled in.
    var leadDetail: String {
        guard let field = EntityBasics.leadField(for: kind) else { return "" }
        return detail(field).trimmed
    }

    /// A short descriptor for cards and rows: the lead detail, else the kind.
    var descriptor: String {
        leadDetail.isEmpty ? kind.title : leadDetail
    }

    // MARK: Ties

    /// Every tie this entity is part of, at either end, oldest first.
    var ties: [Tie] {
        ((outgoingTies ?? []) + (incomingTies ?? [])).sorted { $0.createdAt < $1.createdAt }
    }

    /// Entities this one is directly part of (factions or groups it belongs within).
    var containers: [Entity] {
        (outgoingTies ?? []).filter { $0.kind == .partOf }.compactMap(\.target)
    }

    /// Entities directly part of this one.
    var parts: [Entity] {
        (incomingTies ?? []).filter { $0.kind == .partOf }.compactMap(\.source)
    }
}

extension World {
    /// The world's entities of one kind, by name.
    func entities(of kind: EntityKind) -> [Entity] {
        (entities ?? []).filter { $0.kind == kind }.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }
}
