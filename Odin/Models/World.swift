import Foundation
import SwiftData

/// The top-level container. Everything a user creates belongs to exactly one world.
///
/// CloudKit rules apply to every model: all properties have defaults or are optional,
/// relationships are optional, and nothing is marked unique.
@Model
final class World {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var createdAt: Date = Date()

    /// A world can hold many timelines: one per culture, region or parallel story.
    @Relationship(deleteRule: .cascade, inverse: \Timeline.world)
    var timelines: [Timeline]? = []

    /// Calendars the world's ages can use. Use `sortedCalendars`.
    @Relationship(deleteRule: .cascade, inverse: \WorldCalendar.world)
    var calendars: [WorldCalendar]? = []

    /// Its characters, groups, factions and locations.
    @Relationship(deleteRule: .cascade, inverse: \Entity.world)
    var entities: [Entity]? = []

    /// Its hand-drawn maps, including those of its locations. Use `sortedMaps`.
    @Relationship(deleteRule: .cascade, inverse: \WorldMap.world)
    var maps: [WorldMap]? = []

    init(name: String, summary: String = "") {
        self.name = name
        self.summary = summary
    }

    /// Timelines in the order they were created.
    var sortedTimelines: [Timeline] {
        (timelines ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// Every event in every timeline of the world, oldest first.
    var allEvents: [TimelineEvent] {
        (timelines ?? []).flatMap { $0.events ?? [] }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Gives every named event, location and character without a reference name one, in creation
    /// order, so earlier ones keep the plain name and later duplicates get the numbered ones.
    func assignMissingReferenceNames() {
        for event in allEvents where event.referenceName.isEmpty && !event.title.trimmed.isEmpty {
            event.referenceName = EventReferences.uniqueName(for: event, in: self)
        }
        let mentionable = (entities ?? []).filter { $0.kind.mentionKind != nil }.sorted { $0.createdAt < $1.createdAt }
        for entity in mentionable where entity.referenceName.isEmpty && !entity.name.trimmed.isEmpty {
            entity.referenceName = EntityReferences.uniqueName(for: entity, in: self)
        }
    }

    /// Every era the world's ages use, across all its timelines, offered when making a new age.
    var usedEras: [EraStyle] {
        EraStyle.distinct(in: sortedTimelines.flatMap(\.sortedAges))
    }
}
