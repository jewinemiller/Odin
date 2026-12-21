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
    /// The day of the year it happened on in its age's calendar, counted from 1; nil when only the
    /// year is known. Read it through `calendarDay` and change it with `setDay`.
    var day: Int? = nil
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
    /// The character, group, faction or location this is an important date of, when it was added
    /// from their page (see `Entity.addImportantDate`). The event page links back to it.
    var subject: Entity?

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

    /// The title as shown on the timeline and wherever events are listed: an important date leads
    /// with whose it is ("Bob — Born"), unless its title already names them.
    var headline: String {
        subjectPrefix.map { "\($0) — \(displayTitle)" } ?? displayTitle
    }

    /// What the reference name is made from: the title, led by the subject's name as in `headline`.
    var referenceTitle: String {
        subjectPrefix.map { "\($0) \(title)" } ?? title
    }

    /// For an important date whose title doesn't already name its subject, the subject's name.
    private var subjectPrefix: String? {
        guard let name = subject?.name.trimmed, !name.isEmpty, !title.trimmed.isEmpty,
              !title.localizedCaseInsensitiveContains(name)
        else { return nil }
        return name
    }

    /// The year in its age's calendar, e.g. "1066 CE".
    var displayYear: String {
        age?.formatYear(year) ?? "Year \(year)"
    }

    /// e.g. "1066 CE · late autumn", or with a day in a calendar "1066 CE · December 25".
    var displayDate: String {
        let date = calendarDay.flatMap { age?.calendar?.write(day: $0, year: displayYear) } ?? displayYear
        return dateDetail.isEmpty ? date : "\(date) · \(dateDetail)"
    }

    /// The day it happened on, when its age has a calendar, kept within that calendar's year.
    var calendarDay: Int? {
        guard let day, let calendar = age?.calendar else { return nil }
        return min(max(day, 1), calendar.yearLength)
    }

    /// Sets the day (nil for none), moving the event among its year's events if the day puts it
    /// out of order (see `YearTiming`).
    func setDay(_ newDay: Int?) {
        guard newDay != day else { return }
        day = newDay
        YearTiming.correct(self)
    }
}

// MARK: - Arranging within a year

extension TimelineEvent {
    /// The events sharing this event's year and age, in order, this one included.
    var yearSiblings: [TimelineEvent] {
        age?.events(inYear: year) ?? [self]
    }

    /// Whether the event can move one place earlier without breaking a timing.
    var canMoveEarlierInYear: Bool { orderAfterMoving(by: -1) != nil }
    /// Whether the event can move one place later without breaking a timing.
    var canMoveLaterInYear: Bool { orderAfterMoving(by: 1) != nil }

    /// Moves the event one place earlier (negative) or later (positive) among its year's events.
    func moveInYear(by offset: Int) {
        guard let order = orderAfterMoving(by: offset) else { return }
        TimelineEvent.renumber(order)
    }

    /// The year's order with this event moved, or nil if it can't move that way: it's at the end,
    /// or its timings with other events would no longer hold.
    private func orderAfterMoving(by offset: Int) -> [TimelineEvent]? {
        var siblings = yearSiblings
        guard let index = siblings.firstIndex(of: self) else { return nil }
        let destination = index + offset
        guard siblings.indices.contains(destination) else { return nil }
        siblings.remove(at: index)
        siblings.insert(self, at: destination)
        return YearTiming.isPlaced(self, in: siblings) ? siblings : nil
    }

    /// Fixes the given order as the events' order within their year.
    static func renumber(_ events: [TimelineEvent]) {
        for (index, event) in events.enumerated() where event.orderInYear != index {
            event.orderInYear = index
        }
    }

    /// Changes the year, placing the event last among the events already in its new year,
    /// or where its timings with that year's events put it.
    func moveToYear(_ newYear: Int) {
        guard newYear != year else { return }
        year = newYear
        orderInYear = age?.nextOrder(inYear: newYear, excluding: self) ?? 0
        YearTiming.place(self)
    }

    /// Moves the event to another age, keeping its year number.
    func moveToAge(_ newAge: TimelineAge?) {
        guard newAge != age else { return }
        age = newAge
        orderInYear = newAge?.nextOrder(inYear: year, excluding: self) ?? 0
        YearTiming.place(self)
    }

    /// Used when a timing shorter than a year is set between this event and `anchor`. Already in
    /// the same year, the event moves only if its place no longer fits its timings; otherwise it's
    /// brought into `anchor`'s age and year and placed there by its timings.
    func align(with anchor: TimelineEvent) {
        guard !YearTiming.sharesYear(self, with: anchor) else {
            YearTiming.correct(self)
            return
        }
        moveToAge(anchor.age)
        moveToYear(anchor.year)
    }
}
