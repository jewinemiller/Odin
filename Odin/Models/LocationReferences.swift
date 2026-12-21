import Foundation

/// Naming and finding locations for `#reference-name` mentions (see `References`).
/// Only locations have reference names.
enum LocationReferences {
    /// The name the location would have, given the names other locations in the world already hold.
    static func uniqueName(for location: Entity, in world: World) -> String {
        let taken = Set(world.entities(of: .location).filter { $0 != location }.map(\.referenceName))
        return References.uniqueName(for: location.name, taken: taken)
    }

    /// The name the location has once editing ends: its current one while that still comes from
    /// its name, else a new one.
    static func prospectiveName(for location: Entity, in world: World) -> String {
        let current = location.referenceName
        return References.isName(current, derivedFrom: References.slug(for: location.name)) ? current : uniqueName(for: location, in: world)
    }

    /// Updates a location's reference name after it is renamed, and rewrites every mention of the
    /// old name across the world. Does nothing for other kinds.
    static func commitName(of location: Entity) {
        guard location.kind == .location, !location.isDeleted, let world = location.world else { return }
        let old = location.referenceName
        guard !References.isName(old, derivedFrom: References.slug(for: location.name)) else { return }
        let new = uniqueName(for: location, in: world)
        location.referenceName = new
        guard !old.isEmpty, !new.isEmpty else { return }
        world.rewriteMentions(.location, from: old, to: new)
    }

    static func location(named name: String, in world: World) -> Entity? {
        world.entities(of: .location).first { $0.referenceName == name }
    }

    /// Locations a `#` mention could mean, best first.
    static func matches(for query: String, in world: World, excluding location: Entity?, limit: Int = 12) -> [Entity] {
        let candidates = world.entities(of: .location).filter { $0 != location && !$0.referenceName.isEmpty }
        return References.ranked(candidates, for: query, name: \.referenceName, title: \.name, limit: limit)
    }
}
