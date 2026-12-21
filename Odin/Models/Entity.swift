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
        case .character: "The people of the world, each sketched in full."
        case .group: "Guilds, fellowships, orders and adventuring parties."
        case .faction: "Realms and powers, from empires and coalitions to street gangs."
        }
    }

    var untitledName: String { "Unnamed \(title.lowercased())" }

    /// What the short line under the name is for.
    var epithetLabel: String {
        self == .character ? "Epithet or title" : "Also known as"
    }

    var epithetPrompt: String {
        switch self {
        case .character: "The Grey Wanderer"
        case .group: "The Company of the Vale"
        case .faction: "The Iron Crown"
        }
    }

    var summaryPrompt: String {
        switch self {
        case .character: "Who they are, in a few lines"
        case .group: "What this group is, in a few lines"
        case .faction: "What this faction is, in a few lines"
        }
    }
}

/// A character, group or faction in a world. Everything beyond the name, epithet and summary is a
/// sketch field from the kind's template (`EntitySketch`), stored by key.
@Model
final class Entity {
    var id: UUID = UUID()
    /// `EntityKind` raw value.
    var kindRaw: String = EntityKind.character.rawValue
    var name: String = ""
    /// A short line under the name: "the Grey", "Kingdom of the North".
    var epithet: String = ""
    /// A few lines on who or what this is; shown on cards and at the top of the page.
    var summary: String = ""
    /// Sketch field values by key, as JSON. Kept as text so new fields need no change to the store.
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

    // MARK: Sketch fields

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

    func detail(_ field: SketchField) -> String {
        details[field.key] ?? ""
    }

    func setDetail(_ value: String, for field: SketchField) {
        var all = details
        all[field.key] = value
        details = all
    }

    /// A short descriptor for cards and rows: the epithet, else the kind of group or faction, else the kind.
    var descriptor: String {
        if !epithet.trimmed.isEmpty { return epithet }
        if let type = EntitySketch.typeField(for: kind), !detail(type).trimmed.isEmpty { return detail(type) }
        return kind.title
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
