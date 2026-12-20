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

    init(name: String, summary: String = "") {
        self.name = name
        self.summary = summary
    }

    /// Timelines in the order they were created.
    var sortedTimelines: [Timeline] {
        (timelines ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    /// Every era the world's ages use, across all its timelines, offered when making a new age.
    var usedEras: [EraStyle] {
        EraStyle.distinct(in: sortedTimelines.flatMap(\.sortedAges))
    }
}
