import Foundation
import SwiftData

/// The kinds of thing a world holds: the beings and bodies it is peopled with, and its places.
/// All are `Entity`s, sharing one page, list and editor.
enum EntityKind: String, CaseIterable, Identifiable {
    case character
    case group
    case faction
    case location

    /// The kinds that have relationships with one another (see `Tie`).
    static let peoples: [EntityKind] = [.character, .group, .faction]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .character: "Character"
        case .group: "Group"
        case .faction: "Faction"
        case .location: "Location"
        }
    }

    var pluralTitle: String { title + "s" }

    var systemImage: String {
        switch self {
        case .character: "person"
        case .group: "person.3"
        case .faction: "flag"
        case .location: "mappin.and.ellipse"
        }
    }

    /// What the kind covers, shown while its list is empty.
    var blurb: String {
        switch self {
        case .character: "The people of the world."
        case .group: "Guilds, fellowships, orders and adventuring parties."
        case .faction: "Realms and powers, from empires and coalitions to street gangs."
        case .location: "Lands, cities, wilds and ruins: the places of the world."
        }
    }

    var untitledName: String { "Unnamed \(title.lowercased())" }

    /// Locations have no relationships for now; they only nest.
    var hasRelationships: Bool { self != .location }

    /// The kinds this kind can be part of (see `Entity.nest`): groups and factions within each
    /// other, locations within locations (a hideout in a church in a city).
    var nestingKinds: [EntityKind] {
        switch self {
        case .character: []
        case .group, .faction: [.group, .faction]
        case .location: [.location]
        }
    }

    var canNest: Bool { !nestingKinds.isEmpty }

    /// How free text mentions this kind (`#` locations, `@` characters, groups and factions).
    var mentionKind: MentionKind? {
        MentionKind.allCases.first { $0.entityKinds.contains(self) }
    }

    /// Factions and locations are listed as an outline of what is within what.
    var listsAsOutline: Bool { self == .faction || self == .location }

    /// What deleting one also removes, for the confirmation.
    var deleteNote: String {
        let dates = "Its important dates stay on their timelines."
        return hasRelationships
            ? "Its relationships are removed too. \(dates)"
            : "\(dates) Its maps are kept as maps of the whole world."
    }

    var descriptionPrompt: String {
        switch self {
        case .character: "Who they are, how they look, what they want: anything worth remembering"
        case .group: "What this group is, who belongs and what it does: anything worth remembering"
        case .faction: "What this faction is, what it holds and what it wants: anything worth remembering"
        case .location: "What this place is like, where it lies and what happened there: anything worth remembering"
        }
    }
}

/// A character, group, faction or location in a world: a name, a few basic facts (`EntityBasics`,
/// stored by key; locations have none) and a free-text description.
@Model
final class Entity {
    var id: UUID = UUID()
    /// `EntityKind` raw value.
    var kindRaw: String = EntityKind.character.rawValue
    var name: String = ""
    /// Legacy: no longer shown. `foldRetiredDetails` moves it into the description.
    var epithet: String = ""
    /// The description: everything about this entity, in free text, with `!event`, `#location`
    /// and `@character` mentions (see `References`). Its start shows on cards.
    var summary: String = ""
    /// Locations and characters only: the name `#` and `@` mentions use (see `EntityReferences`);
    /// empty while unnamed.
    var referenceName: String = ""
    /// Basic field values by key, as JSON. Kept as text so new fields need no change to the store.
    var detailsJSON: String = "{}"
    var createdAt: Date = Date()

    var world: World?

    /// Ties in which this entity is the source or the target. Use `ties` for both.
    @Relationship(deleteRule: .cascade, inverse: \Tie.source)
    var outgoingTies: [Tie]? = []
    @Relationship(deleteRule: .cascade, inverse: \Tie.target)
    var incomingTies: [Tie]? = []

    /// Timeline events that are important dates of this entity. Deleting the entity leaves them on
    /// their timelines. Use `sortedDates`.
    @Relationship(deleteRule: .nullify, inverse: \TimelineEvent.subject)
    var importantDates: [TimelineEvent]? = []

    /// Locations only: maps of it. Deleting the location keeps them, as maps of the whole world.
    /// Use `sortedMaps`.
    @Relationship(deleteRule: .nullify, inverse: \WorldMap.location)
    var maps: [WorldMap]? = []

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

    /// The kind, then the lead detail if filled in: "Location · City", or just "Faction".
    var kindAndDescriptor: String {
        [kind.title, leadDetail].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The name, then the lead detail if filled in: "Riverhold · City".
    var nameAndDescriptor: String {
        [displayName, leadDetail].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension World {
    /// The world's entities of one kind, by name.
    func entities(of kind: EntityKind) -> [Entity] {
        (entities ?? []).filter { $0.kind == kind }.sorted(by: Entity.byName)
    }

    /// The world's entities a sign mentions (all characters, groups and factions for `@`), by name.
    func entities(mentionedBy mentionKind: MentionKind) -> [Entity] {
        (entities ?? []).filter { $0.kind.mentionKind == mentionKind }.sorted(by: Entity.byName)
    }
}

extension Entity {
    static func byName(_ lhs: Entity, _ rhs: Entity) -> Bool {
        lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
    }
}
