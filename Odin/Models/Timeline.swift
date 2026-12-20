import Foundation
import SwiftData

/// One chronology within a world, such as the history of a single people.
/// It is divided into ages, each with its own calendar; every timeline has at least one.
@Model
final class Timeline {
    var id: UUID = UUID()
    var name: String = ""
    var summary: String = ""
    var createdAt: Date = Date()

    // Legacy: the single calendar timelines had before ages existed. `ensureAges` copies it
    // into the first age of timelines made back then; nothing else reads it.
    var startYear: Int = 1
    var era: String = ""
    var eraBeforeYear: Bool = false

    var world: World?

    @Relationship(deleteRule: .cascade, inverse: \TimelineEvent.timeline)
    var events: [TimelineEvent]? = []

    @Relationship(deleteRule: .cascade, inverse: \TimelineAge.timeline)
    var ages: [TimelineAge]? = []

    init(name: String, summary: String = "") {
        self.name = name
        self.summary = summary
    }

    /// Ages from earliest to latest.
    var sortedAges: [TimelineAge] {
        (ages ?? []).sorted { ($0.order, $0.createdAt) < ($1.order, $1.createdAt) }
    }

    /// The latest age, where new events go by default.
    var currentAge: TimelineAge? { sortedAges.last }

    /// The name the next age gets if none is given.
    var nextAgeDefaultName: String { TimelineAge.defaultName(at: ages?.count ?? 0) }

    /// The eras its ages already use, earliest first, one per label.
    var usedEras: [EraStyle] {
        var seen = Set<String>()
        return sortedAges.map(\.eraStyle).filter { style in
            !style.era.isEmpty && seen.insert(style.era.lowercased()).inserted
        }
    }

    /// Every event in the order it happened, age by age.
    var sortedEvents: [TimelineEvent] {
        sortedAges.flatMap(\.sortedEvents)
    }

    /// Adds an age after the existing ones. The age must already be inserted in a context.
    func append(_ age: TimelineAge) {
        age.order = (sortedAges.last?.order ?? -1) + 1
        age.timeline = self
    }

    /// The years the events cover, e.g. "1066 – 1100 CE" or "500 BC – AD 30",
    /// or where the timeline begins if it has no events.
    var spanDescription: String {
        let ordered = sortedEvents
        guard let first = ordered.first, let last = ordered.last else {
            guard let age = sortedAges.first else { return "No events" }
            return "Begins \(age.formatYear(age.startYear))"
        }
        if let age = first.age, first.age == last.age {
            return age.formatSpan(from: first.year, to: last.year)
        }
        return "\(first.displayYear) – \(last.displayYear)"
    }

    /// Makes sure the timeline has an age and that every event belongs to one.
    /// Timelines made before ages existed get a first age built from their old calendar.
    func ensureAges(in context: ModelContext) {
        let firstAge = sortedAges.first ?? makeFirstAge(in: context)
        for event in events ?? [] where event.age == nil {
            event.age = firstAge
        }
    }

    private func makeFirstAge(in context: ModelContext) -> TimelineAge {
        let age = TimelineAge(
            name: TimelineAge.defaultName(at: 0),
            era: era,
            eraBeforeYear: eraBeforeYear,
            startYear: startYear
        )
        context.insert(age)
        append(age)
        return age
    }
}
