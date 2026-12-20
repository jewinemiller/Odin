import Foundation
import SwiftData

/// One chronology within a world, such as the history of a single people.
@Model
final class Timeline {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var createdAt: Date = Date()

    var world: World?

    @Relationship(deleteRule: .cascade, inverse: \TimelineEvent.timeline)
    var events: [TimelineEvent]? = []

    init(name: String, summary: String = "") {
        self.name = name
        self.summary = summary
    }

    /// Events in chronological order. Events in the same year keep the order they were added.
    var sortedEvents: [TimelineEvent] {
        (events ?? []).sorted { ($0.year, $0.createdAt) < ($1.year, $1.createdAt) }
    }

    /// e.g. "Year 1 – 412", or nil when there are no events.
    var spanDescription: String? {
        let ordered = sortedEvents
        guard let first = ordered.first, let last = ordered.last else { return nil }
        if first.year == last.year { return "Year \(first.year)" }
        return "Year \(first.year) – \(last.year)"
    }
}
