import Foundation
import SwiftData

/// An entity's important dates (a birth, a founding, a sack) are ordinary timeline events whose
/// `subject` is the entity: they sit on the timeline like any other event, can be given an account
/// and links on their own page, and that page links back to the entity.
extension Entity {
    /// Adds an important date: a new event titled `title` in `age`, in `year`, last among that
    /// year's events.
    @discardableResult
    func addImportantDate(titled title: String, in age: TimelineAge, year: Int, context: ModelContext) -> TimelineEvent {
        let event = age.addEvent(titled: title, year: year, context: context)
        event.subject = self
        EventReferences.commitName(of: event)
        return event
    }

    /// The important dates, by timeline in the world's order, then in order along each timeline.
    var sortedDates: [TimelineEvent] {
        World.inTimelineOrder(importantDates ?? [], timelines: world?.sortedTimelines ?? [])
    }

    /// Events whose accounts mention this entity (`@name` or `#name`), in timeline order.
    var mentioningEvents: [TimelineEvent] {
        guard let mentionKind = kind.mentionKind, !referenceName.isEmpty, let world else { return [] }
        let events = world.allEvents.filter { References.mentionedNames(mentionKind, in: $0.summary).contains(referenceName) }
        return World.inTimelineOrder(events, timelines: world.sortedTimelines)
    }
}

extension World {
    /// Events grouped by timeline (in the world's order), each timeline's in its own order.
    static func inTimelineOrder(_ events: [TimelineEvent], timelines: [Timeline]) -> [TimelineEvent] {
        func timelineIndex(_ event: TimelineEvent) -> Int {
            timelines.firstIndex { $0 == event.timeline } ?? timelines.count
        }
        return events.sorted { lhs, rhs in
            let left = timelineIndex(lhs), right = timelineIndex(rhs)
            return left != right ? left < right : lhs.precedes(rhs)
        }
    }
}

extension TimelineAge {
    /// A new event in this age, in `year`, last among that year's events.
    func addEvent(titled title: String = "", year: Int, context: ModelContext) -> TimelineEvent {
        let event = TimelineEvent(title: title, year: year)
        event.orderInYear = nextOrder(inYear: year)
        context.insert(event)
        event.timeline = timeline
        event.age = self
        return event
    }
}

extension TimelineEvent {
    /// Whether this event comes before `other` on their shared timeline: by age, then year (as the
    /// age counts), then order within the year.
    func precedes(_ other: TimelineEvent) -> Bool {
        let left = (age?.order ?? 0, age?.position(of: self) ?? year, orderInYear)
        let right = (other.age?.order ?? 0, other.age?.position(of: other) ?? other.year, other.orderInYear)
        return left != right ? left < right : createdAt < other.createdAt
    }
}
