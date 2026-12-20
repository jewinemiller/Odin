import Foundation
import SwiftData

/// Something that happened at a point on a timeline.
@Model
final class TimelineEvent {
    var id: UUID = UUID()
    var title: String = ""
    var summary: String = ""
    /// Position on the timeline. Years can be negative, for events before a calendar's epoch.
    var year: Int = 0
    /// Optional free-text detail about when, such as "late autumn" or "the third night of the siege".
    var dateDetail: String = ""
    var isTurningPoint: Bool = false
    /// Order among the events of the same year in the same age, lowest first. Fantasy calendars
    /// have no reliable months, so the order within a year is arranged by hand.
    var orderInYear: Int = 0
    /// How other events link to this one in their accounts, as `!reference-name`. Unique within the world;
    /// assigned when the event is named (see `EventReferences.commitName`), empty while untitled.
    var referenceName: String = ""
    var createdAt: Date = Date()

    var timeline: Timeline?
    /// The age the event happened in, which gives its year an era.
    var age: TimelineAge?

    /// Links in its Lore, by which end of the link this event is (see `EventLink`). Use `links` for both.
    @Relationship(deleteRule: .cascade, inverse: \EventLink.source)
    var outgoingLinks: [EventLink]? = []
    @Relationship(deleteRule: .cascade, inverse: \EventLink.target)
    var incomingLinks: [EventLink]? = []

    init(title: String = "", year: Int) {
        self.title = title
        self.year = year
    }

    var displayTitle: String {
        title.isEmpty ? "Untitled event" : title
    }

    /// The year in its age's calendar, e.g. "1066 CE".
    var displayYear: String {
        age?.formatYear(year) ?? "Year \(year)"
    }

    /// e.g. "1066 CE · late autumn".
    var displayDate: String {
        dateDetail.isEmpty ? displayYear : "\(displayYear) · \(dateDetail)"
    }
}

// MARK: - Arranging within a year

extension TimelineEvent {
    /// The events sharing this event's year and age, in order, this one included.
    var yearSiblings: [TimelineEvent] {
        age?.events(inYear: year) ?? [self]
    }

    var canMoveEarlierInYear: Bool { yearSiblings.first != self }
    var canMoveLaterInYear: Bool { yearSiblings.last != self }

    /// Moves the event one place earlier (negative) or later (positive) among its year's events.
    func moveInYear(by offset: Int) {
        var siblings = yearSiblings
        guard let index = siblings.firstIndex(of: self) else { return }
        let destination = min(max(index + offset, 0), siblings.count - 1)
        guard destination != index else { return }
        siblings.remove(at: index)
        siblings.insert(self, at: destination)
        TimelineEvent.renumber(siblings)
    }

    /// Fixes the given order as the events' order within their year.
    static func renumber(_ events: [TimelineEvent]) {
        for (index, event) in events.enumerated() where event.orderInYear != index {
            event.orderInYear = index
        }
    }

    /// Changes the year, placing the event last among the events already in its new year.
    func moveToYear(_ newYear: Int) {
        guard newYear != year else { return }
        year = newYear
        orderInYear = age?.nextOrder(inYear: newYear, excluding: self) ?? 0
    }
}
