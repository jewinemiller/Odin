import Foundation

/// Keeps the order of a year's events true to the timings recorded between them.
///
/// Timed links between events of the same year (and age) tie them together: "B is 3 days after A",
/// "C is 1 week after A". Events with a day in their age's calendar are tied to one another by
/// their days. Following those ties gives every connected event a time relative to the others.
/// The year's order must agree with those times; untimed events can sit anywhere.
/// Months count as 730 hours. Calendars may be invented, so this is only for ordering.
enum YearTiming {
    /// Hours relative to `event` (at 0) for every event joined to it by timed links within its year,
    /// itself included, keyed by event id. Contradictory timings keep the first path found.
    static func offsets(around event: TimelineEvent) -> [UUID: Double] {
        var offsets = [event.id: 0.0]
        var queue = [event]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            for link in current.links {
                guard let other = link.counterpart(of: current), offsets[other.id] == nil,
                      sharesYear(other, with: current),
                      let hours = link.storedTiming(seenFrom: current).signedHours
                else { continue }
                offsets[other.id] = offsets[current.id]! + hours
                queue.append(other)
            }
            guard let day = current.calendarDay else { continue }
            for other in current.yearSiblings where offsets[other.id] == nil {
                guard let otherDay = other.calendarDay else { continue }
                offsets[other.id] = offsets[current.id]! + Double(otherDay - day) * TimeUnit.days.hours
                queue.append(other)
            }
        }
        return offsets
    }

    /// Whether `event` sits where its timings say within `order` (its year's events, in order).
    static func isPlaced(_ event: TimelineEvent, in order: [TimelineEvent]) -> Bool {
        let offsets = offsets(around: event)
        guard offsets.count > 1, let index = order.firstIndex(of: event) else { return true }
        let mine = offsets[event.id] ?? 0
        return order.enumerated().allSatisfy { position, other in
            guard other != event, let theirs = offsets[other.id] else { return true }
            if theirs < mine { return position < index }
            if theirs > mine { return position > index }
            return true
        }
    }

    /// Moves the event to where its timings put it: just after the last timed event at or before
    /// its time (so it follows events simultaneous with it and those in between), or just before
    /// the earliest one if it comes first. The other events keep their places.
    static func place(_ event: TimelineEvent) {
        let offsets = offsets(around: event)
        guard offsets.count > 1 else { return }
        let mine = offsets[event.id] ?? 0
        var order = event.yearSiblings.filter { $0 != event }
        let timed = order.indices.filter { offsets[order[$0].id] != nil }
        let lastAtOrBefore = timed.last { offsets[order[$0].id]! <= mine }
        let index = lastAtOrBefore.map { $0 + 1 } ?? timed.first ?? order.count
        order.insert(event, at: index)
        TimelineEvent.renumber(order)
    }

    /// Places the event again if a move left it out of step with its timings.
    static func correct(_ event: TimelineEvent) {
        if !isPlaced(event, in: event.yearSiblings) { place(event) }
    }

    /// Whether two events share a timeline, age and year, so a timing between them orders them.
    static func sharesYear(_ event: TimelineEvent, with other: TimelineEvent) -> Bool {
        event.timeline != nil && event.timeline == other.timeline && event.age == other.age && event.year == other.year
    }
}

extension TimeUnit {
    /// Rough length, for ordering only.
    var hours: Double {
        switch self {
        case .hours: 1
        case .days: 24
        case .weeks: 168
        case .months: 730
        case .years: 8766
        }
    }

    /// Units that keep two events within one year, offered for events on the same timeline.
    static let withinYear: [TimeUnit] = [.hours, .days, .weeks, .months]
}

extension EventTiming {
    /// Hours the other event is after (positive) or before (negative); nil when not a known time.
    var signedHours: Double? {
        switch self {
        case .sameTime, .sameYear: 0
        case .before(let span): -Double(span.amount) * span.unit.hours
        case .after(let span): Double(span.amount) * span.unit.hours
        case .unset, .earlierInYear, .laterInYear, .earlierAge, .laterAge: nil
        }
    }
}
