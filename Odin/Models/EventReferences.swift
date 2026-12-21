import Foundation

/// Naming and finding events for `!reference-name` mentions (see `References`).
enum EventReferences {
    /// The name the event would have, given the names other events in the world already hold.
    static func uniqueName(for event: TimelineEvent, in world: World) -> String {
        References.uniqueName(for: event.referenceTitle, taken: Set(world.allEvents.filter { $0 != event }.map(\.referenceName)))
    }

    /// The name the event has once editing ends: its current one while that still comes from its
    /// title, else a new one.
    static func prospectiveName(for event: TimelineEvent, in world: World) -> String {
        let current = event.referenceName
        return References.isName(current, derivedFrom: References.slug(for: event.referenceTitle)) ? current : uniqueName(for: event, in: world)
    }

    /// Updates the event's reference name after its title (or its subject's name) is edited, and rewrites every mention of
    /// the old name across the world so links keep working.
    static func commitName(of event: TimelineEvent) {
        guard let world = event.timeline?.world else { return }
        let old = event.referenceName
        guard !References.isName(old, derivedFrom: References.slug(for: event.referenceTitle)) else { return }
        let new = uniqueName(for: event, in: world)
        event.referenceName = new
        guard !old.isEmpty, !new.isEmpty else { return }
        world.rewriteMentions(.event, from: old, to: new)
    }

    static func event(named name: String, in world: World) -> TimelineEvent? {
        world.allEvents.first { $0.referenceName == name }
    }

    /// Events a `!` mention could mean, best first.
    static func matches(for query: String, in world: World, excluding event: TimelineEvent?, limit: Int = 12) -> [TimelineEvent] {
        let candidates = world.allEvents.filter { $0 != event && !$0.referenceName.isEmpty }
        return References.ranked(candidates, for: query, name: \.referenceName, title: \.title, limit: limit)
    }
}
