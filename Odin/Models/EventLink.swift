import Foundation
import SwiftData

/// A link between two events, shown in each one's Lore. Links run both ways; `source` and `target`
/// only fix the point of view the stored timing is written from.
///
/// A link is made when an account mentions another event (`isFromMention`), or by hand.
/// For events on different timelines, whose calendars can't be compared, the link records
/// how they line up in time.
@Model
final class EventLink {
    /// How the target lines up with the source in time.
    enum TimingKind: String, CaseIterable {
        case unset
        case sameTime
        case before
        case after
    }

    var id: UUID = UUID()
    var createdAt: Date = Date()
    var source: TimelineEvent?
    var target: TimelineEvent?
    /// Made because one account mentions the other. Such links come and go with the mention,
    /// unless timing has been set on them, which keeps them.
    var isFromMention: Bool = false
    /// `TimingKind` raw value, from the source's point of view: the target happened … the source.
    var timingKind: String = TimingKind.unset.rawValue
    /// For `before` and `after`: how far apart, counted in `timingUnit`. (Named before units existed,
    /// when it always counted years.)
    var timingYears: Int = 0
    /// `TimeUnit` raw value for `timingYears`.
    var timingUnit: String = TimeUnit.years.rawValue

    init(isFromMention: Bool = false) {
        self.isFromMention = isFromMention
    }

    /// The other end of the link, seen from `event`.
    func counterpart(of event: TimelineEvent) -> TimelineEvent? {
        source == event ? target : source
    }

    private var storedSpan: TimeSpan {
        TimeSpan(amount: timingYears, unit: TimeUnit(rawValue: timingUnit) ?? .years)
    }

    /// The timing as written down, seen from `event`: the counterpart happened … `event`.
    func storedTiming(seenFrom event: TimelineEvent) -> EventTiming {
        let timing: EventTiming = switch TimingKind(rawValue: timingKind) ?? .unset {
        case .unset: .unset
        case .sameTime: .sameTime
        case .before: .before(storedSpan)
        case .after: .after(storedSpan)
        }
        return source == event ? timing : timing.reversed
    }

    /// Records timing seen from `event`: the counterpart happened … `event`.
    func setTiming(_ timing: EventTiming, seenFrom event: TimelineEvent) {
        let stored = source == event ? timing : timing.reversed
        switch stored {
        case .sameTime, .sameYear:
            timingKind = TimingKind.sameTime.rawValue
        case .before(let span):
            timingKind = TimingKind.before.rawValue
            store(span)
        case .after(let span):
            timingKind = TimingKind.after.rawValue
            store(span)
        case .unset, .earlierAge, .laterAge, .earlierInYear, .laterInYear:
            timingKind = TimingKind.unset.rawValue
        }
    }

    private func store(_ span: TimeSpan) {
        timingYears = span.amount
        timingUnit = span.unit.rawValue
    }

    /// Whether the two events sit on different timelines, so their dates can't be compared.
    var crossesTimelines: Bool {
        source?.timeline != target?.timeline
    }

    /// The timing to show from `event`'s side. Across timelines, as recorded. On a shared timeline,
    /// as recorded while both events are in the same year (timings there are shorter than a year),
    /// otherwise worked out from their years.
    func timing(seenFrom event: TimelineEvent) -> EventTiming {
        guard let other = counterpart(of: event) else { return .unset }
        let stored = storedTiming(seenFrom: event)
        if crossesTimelines { return stored }
        if stored != .unset, YearTiming.sharesYear(event, with: other) { return stored }
        return EventTiming.computed(between: event, and: other) ?? stored
    }
}

/// A unit for how far apart two events are. Calendars in a world may be invented, so these are
/// only rough measures of time, not dates.
enum TimeUnit: String, CaseIterable, Identifiable {
    case hours
    case days
    case weeks
    case months
    case years

    var id: String { rawValue }

    /// "Hours", for pickers.
    var title: String { rawValue.capitalized }

    /// "1 day", "3 days".
    func count(_ amount: Int) -> String {
        amount == 1 ? "1 \(rawValue.dropLast())" : "\(amount) \(rawValue)"
    }
}

/// An amount of time, such as 3 weeks.
struct TimeSpan: Equatable {
    var amount: Int
    var unit: TimeUnit

    var description: String { unit.count(amount) }
}

/// When one event happened relative to another.
enum EventTiming: Equatable {
    case unset
    case sameTime
    case sameYear
    case earlierInYear
    case laterInYear
    case before(TimeSpan)
    case after(TimeSpan)
    case earlierAge
    case laterAge

    /// The same timing seen from the other event.
    var reversed: EventTiming {
        switch self {
        case .before(let span): .after(span)
        case .after(let span): .before(span)
        case .earlierAge: .laterAge
        case .laterAge: .earlierAge
        case .earlierInYear: .laterInYear
        case .laterInYear: .earlierInYear
        case .unset, .sameTime, .sameYear: self
        }
    }

    /// e.g. "12 years before", "3 days after", "At the same time".
    var description: String {
        switch self {
        case .unset: "Timing not set"
        case .sameTime: "At the same time"
        case .sameYear: "In the same year"
        case .earlierInYear: "Earlier in the same year"
        case .laterInYear: "Later in the same year"
        case .before(let span): "\(span.description) before"
        case .after(let span): "\(span.description) after"
        case .earlierAge: "In an earlier age"
        case .laterAge: "In a later age"
        }
    }

    /// The description as a linked event's row reads it, e.g. "12 years before this event".
    var rowDescription: String {
        switch self {
        case .before, .after: "\(description) this event"
        default: description
        }
    }

    /// How `other` lines up with `event` when both are on the same timeline; nil when they aren't.
    static func computed(between event: TimelineEvent, and other: TimelineEvent) -> EventTiming? {
        guard event.timeline != nil, event.timeline == other.timeline,
              let age = event.age, let otherAge = other.age
        else { return nil }
        guard age == otherAge else {
            return (otherAge.order, otherAge.createdAt) < (age.order, age.createdAt) ? .earlierAge : .laterAge
        }
        let difference = age.position(of: other) - age.position(of: event)
        if difference == 0 {
            if other.orderInYear == event.orderInYear { return .sameYear }
            return other.orderInYear < event.orderInYear ? .earlierInYear : .laterInYear
        }
        let span = TimeSpan(amount: abs(difference), unit: .years)
        return difference > 0 ? .after(span) : .before(span)
    }
}

// MARK: - Events' links

extension TimelineEvent {
    /// Every link this event is part of, at either end, oldest first.
    var links: [EventLink] {
        ((outgoingLinks ?? []) + (incomingLinks ?? [])).sorted { $0.createdAt < $1.createdAt }
    }

    func link(with other: TimelineEvent) -> EventLink? {
        links.first { $0.counterpart(of: self) == other }
    }

    /// Whether this event's account mentions `other`.
    func mentions(_ other: TimelineEvent) -> Bool {
        guard !other.referenceName.isEmpty else { return false }
        return References.mentionedNames(.event, in: summary).contains(other.referenceName)
    }

    /// After an edit of the account: links the events newly mentioned in it (not those already
    /// mentioned in `earlierNames`, so an unlinked mention stays unlinked), and drops mention links
    /// whose mention is gone from both accounts. A dropped link that has timing set is kept.
    func syncMentionLinks(newSince earlierNames: Set<String>) {
        guard let context = modelContext, let world = timeline?.world else { return }
        let mentioned = References.mentionedNames(.event, in: summary)
            .compactMap { EventReferences.event(named: $0, in: world) }
            .filter { $0 != self }
        let added = mentioned.filter { !earlierNames.contains($0.referenceName) }
        for other in added where link(with: other) == nil {
            let link = EventLink(isFromMention: true)
            context.insert(link)
            link.source = self
            link.target = other
        }
        for link in links where link.isFromMention {
            guard let other = link.counterpart(of: self), !mentioned.contains(other), !other.mentions(self) else { continue }
            if link.storedTiming(seenFrom: self) == .unset {
                context.delete(link)
            } else {
                link.isFromMention = false
            }
        }
    }
}
