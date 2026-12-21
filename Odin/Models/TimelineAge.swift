import Foundation
import SwiftData

/// One age of a timeline, with its own way of reckoning years, e.g. "BC" counting down, then "AD",
/// or the Second and Third Ages. Years restart in each age; ages follow one another in `order`.
@Model
final class TimelineAge {
    var id: UUID = UUID()
    var name: String = ""
    /// The label written with every year in this age, such as "CE", "BC" or "T.A.". Empty for plain years.
    var era: String = ""
    /// Whether the era is written before the year ("AD 1066") or after it ("1066 CE").
    var eraBeforeYear: Bool = false
    /// Whether years get smaller as time passes, as with BC.
    var countsDown: Bool = false
    /// The year the age begins. The first event added to it defaults to this year.
    var startYear: Int = 0
    /// Position among the timeline's ages, earliest first.
    var order: Int = 0
    var createdAt: Date = Date()

    var timeline: Timeline?
    /// The calendar the age's years are divided by, which lets its events fall on a day. Nil for
    /// years only.
    var calendar: WorldCalendar?

    @Relationship(deleteRule: .cascade, inverse: \TimelineEvent.age)
    var events: [TimelineEvent]? = []

    init(name: String, era: String = "", eraBeforeYear: Bool = false, countsDown: Bool = false, startYear: Int = 0) {
        self.name = name
        self.era = era
        self.eraBeforeYear = eraBeforeYear
        self.countsDown = countsDown
        self.startYear = startYear
    }

    var displayName: String {
        name.isEmpty ? "Untitled age" : name
    }

    /// Events in the order they happened: by year (descending when the age counts down), then by
    /// their arranged order within the year.
    var sortedEvents: [TimelineEvent] {
        (events ?? []).sorted {
            (position(of: $0), $0.orderInYear, $0.createdAt) < (position(of: $1), $1.orderInYear, $1.createdAt)
        }
    }

    /// The events of one year, in their arranged order.
    func events(inYear year: Int) -> [TimelineEvent] {
        sortedEvents.filter { $0.year == year }
    }

    /// The order that puts an event last among the year's events.
    func nextOrder(inYear year: Int, excluding event: TimelineEvent? = nil) -> Int {
        let orders = (events ?? []).filter { $0.year == year && $0 != event }.map(\.orderInYear)
        return (orders.max() ?? -1) + 1
    }

    /// Runs of events that share a year, in order. Only years with more than one event can be arranged.
    var sharedYears: [[TimelineEvent]] {
        var groups: [[TimelineEvent]] = []
        for event in sortedEvents {
            if let last = groups.last?.last, last.year == event.year {
                groups[groups.count - 1].append(event)
            } else {
                groups.append([event])
            }
        }
        return groups.filter { $0.count > 1 }
    }

    /// The year a new event defaults to: the start of the age, or one year on from its latest event.
    var nextYear: Int {
        guard let last = sortedEvents.last else { return startYear }
        return last.year + (countsDown ? -1 : 1)
    }

    /// A year in this age, e.g. "1066 CE", "AD 1066" or "Year 1066".
    func formatYear(_ year: Int) -> String {
        TimelineAge.format(year: "\(year)", era: era, eraBeforeYear: eraBeforeYear)
    }

    /// A range of years in this age, e.g. "1066 – 1100 CE".
    func formatSpan(from first: Int, to last: Int) -> String {
        if first == last { return formatYear(first) }
        return TimelineAge.format(year: "\(first) – \(last)", era: era, eraBeforeYear: eraBeforeYear)
    }

    /// e.g. "Begins 500 BC".
    /// "Begins 1066 CE", plus the calendar it uses: "Begins 1066 CE · The Reckoning of Kings".
    var calendarDescription: String {
        let begins = "Begins \(formatYear(startYear))"
        return calendar.map { "\(begins) · \($0.displayName)" } ?? begins
    }

    /// How this age writes its era, for offering the same era to another age.
    var eraStyle: EraStyle {
        EraStyle(era: era, eraBeforeYear: eraBeforeYear, countsDown: countsDown)
    }

    /// Where an event falls in the age's flow of time: its year, negated when the age counts down.
    func position(of event: TimelineEvent) -> Int {
        countsDown ? -event.year : event.year
    }

    /// Places an era label around a year (or range of years). With no era, the year reads "Year …".
    static func format(year: String, era: String, eraBeforeYear: Bool) -> String {
        let era = era.trimmed
        if era.isEmpty { return "Year \(year)" }
        return eraBeforeYear ? "\(era) \(year)" : "\(year) \(era)"
    }

    private static let ordinals = ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth", "Tenth"]

    /// The name an age gets if none is given: "The First Age", "The Second Age", …
    static func defaultName(at index: Int) -> String {
        guard ordinals.indices.contains(index) else { return "Age \(index + 1)" }
        return "The \(ordinals[index]) Age"
    }
}

/// An era label and the way it is written and counted, as one age uses it.
struct EraStyle: Hashable {
    let era: String
    let eraBeforeYear: Bool
    let countsDown: Bool

    /// The eras the given ages use, in order, one per label (the first age to use a label decides its style).
    static func distinct(in ages: [TimelineAge]) -> [EraStyle] {
        var seen = Set<String>()
        return ages.map(\.eraStyle).filter { style in
            !style.era.isEmpty && seen.insert(style.era.lowercased()).inserted
        }
    }
}
