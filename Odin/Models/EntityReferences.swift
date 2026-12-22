import Foundation
import SwiftData

/// Naming and finding entities for mentions: `#` locations and `@` characters, groups and
/// factions (see `References`). Only kinds with a mention sign (`EntityKind.mentionKind`) have
/// reference names, unique among everything that sign mentions.
enum EntityReferences {
    /// The name the entity would have, given the names others its sign mentions already hold.
    static func uniqueName(for entity: Entity, in world: World) -> String {
        let others = entity.kind.mentionKind.map(world.entities(mentionedBy:)) ?? world.entities(of: entity.kind)
        let taken = Set(others.filter { $0 != entity }.map(\.referenceName))
        return References.uniqueName(for: entity.name, taken: taken)
    }

    /// The name the entity has once editing ends: its current one while that still comes from its
    /// name, else a new one.
    static func prospectiveName(for entity: Entity, in world: World) -> String {
        let current = entity.referenceName
        return References.isName(current, derivedFrom: References.slug(for: entity.name)) ? current : uniqueName(for: entity, in: world)
    }

    /// Updates the entity's reference name after it is named or renamed, and rewrites every mention
    /// of the old name across the world. Does nothing for kinds that can't be mentioned.
    static func commitName(of entity: Entity) {
        guard let mentionKind = entity.kind.mentionKind, !entity.isDeleted, let world = entity.world else { return }
        let old = entity.referenceName
        guard !References.isName(old, derivedFrom: References.slug(for: entity.name)) else { return }
        let new = uniqueName(for: entity, in: world)
        entity.referenceName = new
        guard !old.isEmpty, !new.isEmpty else { return }
        world.rewriteMentions(mentionKind, from: old, to: new)
    }

    static func entity(named name: String, kind: MentionKind, in world: World) -> Entity? {
        world.entities(mentionedBy: kind).first { $0.referenceName == name }
    }

    /// Entities a mention with this sign could mean, best first.
    static func matches(for query: String, kind: MentionKind, in world: World, excluding entity: Entity?, limit: Int = 12) -> [Entity] {
        let candidates = world.entities(mentionedBy: kind).filter { $0 != entity && !$0.referenceName.isEmpty }
        return References.ranked(candidates, for: query, name: \.referenceName, title: \.name, limit: limit)
    }

    /// Creates a blank character for each `@name` in `text` that names no one (no character, group
    /// or faction) yet, so it can be
    /// filled out later. Only mentions not already in `earlierNames` (those added in this edit)
    /// count, so deleting a character doesn't bring it back the next time an old text is edited.
    static func createMentionedCharacters(in text: String, newSince earlierNames: Set<String>, world: World, context: ModelContext) {
        for typed in References.typedMentions(.person, in: text) {
            let name = typed.lowercased()
            guard !earlierNames.contains(name), entity(named: name, kind: .person, in: world) == nil else { continue }
            let character = Entity(kind: .character, name: displayName(fromTyped: typed))
            context.insert(character)
            character.world = world
            commitName(of: character)
        }
    }

    /// "Aldric-the-Bold" → "Aldric the Bold". Typed all in lowercase, each word is capitalized:
    /// "aldric-vane" → "Aldric Vane".
    private static func displayName(fromTyped typed: String) -> String {
        let words = typed.split(separator: "-").map(String.init)
        guard typed == typed.lowercased() else { return words.joined(separator: " ") }
        return words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}
