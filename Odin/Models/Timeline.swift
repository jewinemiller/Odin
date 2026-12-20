import Foundation
import SwiftData

/// One chronology within a world, such as the history of a single people.
/// Each timeline keeps its own calendar: the year it begins and an optional era label.
@Model
final class Timeline {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var createdAt: Date = Date()

    /// The year the timeline begins. The first event added defaults to it.
    var startYear: Int = 1
    /// The era a year is reckoned in, such as "CE", "AD" or "Third Age". Empty for plain years.
    var era: String = ""
    /// Whether the era is written before the year ("AD 1066") or after it ("1066 CE").
    var eraBeforeYear: Bool = false

    var world: World?

    @Relationship(deleteRule: .cascade, inverse: \TimelineEvent.timeline)
    var events: [TimelineEvent]? = []

    init(name: String, summary: String = "", startYear: Int = 1, era: String = "", eraBeforeYear: Bool = false) {
        self.name = name
        self.summary = summary
        self.startYear = startYear
        self.era = era
        self.eraBeforeYear = eraBeforeYear
    }

    /// Events in chronological order. Events in the same year keep the order they were added.
    var sortedEvents: [TimelineEvent] {
        (events ?? []).sorted { ($0.year, $0.createdAt) < ($1.year, $1.createdAt) }
    }

    /// A year written in this timeline's calendar, e.g. "1066 CE", "AD 1066" or "Year 1066".
    func formatYear(_ year: Int) -> String {
        Timeline.format(year: "\(year)", era: era, eraBeforeYear: eraBeforeYear)
    }

    /// The years the events cover, e.g. "1066 – 1100 CE", or where the timeline begins if it has no events.
    var spanDescription: String {
        let ordered = sortedEvents
        guard let first = ordered.first?.year, let last = ordered.last?.year else {
            return "Begins \(formatYear(startYear))"
        }
        if first == last { return formatYear(first) }
        return Timeline.format(year: "\(first) – \(last)", era: era, eraBeforeYear: eraBeforeYear)
    }

    /// Places an era label around a year (or range of years). With no era, the year reads "Year …".
    static func format(year: String, era: String, eraBeforeYear: Bool) -> String {
        let era = era.trimmed
        if era.isEmpty { return "Year \(year)" }
        return eraBeforeYear ? "\(era) \(year)" : "\(year) \(era)"
    }
}
