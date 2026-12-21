import Foundation
import SwiftData

/// A world's way of dividing a year into named units (seasons, months, …), any number of levels
/// deep, and of writing a day. Ages choose a calendar (`TimelineAge.calendar`); their events can
/// then fall on a day (`TimelineEvent.day`), stored as the day of the year. Days are the smallest
/// unit.
@Model
final class WorldCalendar {
    var id: UUID = UUID()
    var name: String = ""
    /// Days in a year while the calendar has no units. With units, a year is as long as they are.
    var daysWithoutUnits: Int = 365
    /// How a day is written, with tokens such as `{unit}` and `{day of unit}` (see
    /// `CalendarFormat`). Empty uses `CalendarFormat.defaultFormat`.
    var dateFormat: String = ""
    var createdAt: Date = Date()

    var world: World?

    /// Every unit, at every level. Use `topUnits` and `CalendarUnit.sortedChildren`.
    @Relationship(deleteRule: .cascade, inverse: \CalendarUnit.calendar)
    var units: [CalendarUnit]? = []

    /// Ages reckoned by this calendar. Deleting the calendar leaves them with years only.
    @Relationship(deleteRule: .nullify, inverse: \TimelineAge.calendar)
    var ages: [TimelineAge]? = []

    init(name: String = "") {
        self.name = name
    }

    var displayName: String {
        name.trimmed.isEmpty ? "Untitled calendar" : name
    }
}

/// One division of a calendar's year, such as a season or a month. It is a number of days, or is
/// divided into sub-units of its own and is as long as they are.
@Model
final class CalendarUnit {
    var id: UUID = UUID()
    var name: String = ""
    /// Days in the unit while it has no sub-units.
    var length: Int = 30
    /// Position among its siblings, earliest first.
    var order: Int = 0
    var createdAt: Date = Date()

    var calendar: WorldCalendar?
    /// The unit this one divides; nil for the year's own units.
    var parent: CalendarUnit?
    @Relationship(deleteRule: .cascade, inverse: \CalendarUnit.parent)
    var children: [CalendarUnit]? = []

    init(name: String = "", length: Int = 30) {
        self.name = name
        self.length = length
    }

    var displayName: String {
        name.trimmed.isEmpty ? "Untitled" : name
    }
}

// MARK: - Structure

extension WorldCalendar {
    /// The units the year divides into directly, in order.
    var topUnits: [CalendarUnit] {
        (units ?? []).filter { $0.parent == nil }.sorted(by: CalendarUnit.inOrder)
    }

    var yearLength: Int {
        topUnits.isEmpty ? max(daysWithoutUnits, 1) : topUnits.reduce(0) { $0 + $1.days }
    }

    /// The smallest units (those not divided further), earliest first. A day falls in one of them.
    var leaves: [CalendarUnit] {
        topUnits.flatMap(\.leaves)
    }

    /// How many levels of units deep the calendar goes.
    var depth: Int {
        topUnits.map(\.depth).max() ?? 0
    }

    /// Every unit, earliest first, each before its sub-units, with its level (1 for the year's own).
    var outline: [(unit: CalendarUnit, level: Int)] {
        func walk(_ units: [CalendarUnit], level: Int) -> [(unit: CalendarUnit, level: Int)] {
            units.flatMap { [($0, level)] + walk($0.sortedChildren, level: level + 1) }
        }
        return walk(topUnits, level: 1)
    }

    /// Where day `day` of the year falls: the unit at each level, outermost first, with the day
    /// within it (counted from 1). Days beyond the year count as its last day.
    func position(ofDay day: Int) -> CalendarPosition {
        let dayOfYear = min(max(day, 1), yearLength)
        var levels: [(unit: CalendarUnit, day: Int)] = []
        var remaining = dayOfYear
        var siblings = topUnits
        while let (unit, offset) = Self.unit(containing: remaining, among: siblings) {
            remaining -= offset
            levels.append((unit, remaining))
            siblings = unit.sortedChildren
        }
        return CalendarPosition(dayOfYear: dayOfYear, levels: levels)
    }

    /// The day of the year that is day `day` of `unit`.
    func dayOfYear(_ day: Int, in unit: CalendarUnit) -> Int {
        start(of: unit) + min(max(day, 1), unit.days) - 1
    }

    /// The day of the year `unit` begins on.
    func start(of unit: CalendarUnit) -> Int {
        var start = 1
        var current: CalendarUnit? = unit
        while let step = current {
            let siblings = step.parent?.sortedChildren ?? topUnits
            start += siblings.prefix { $0 != step }.reduce(0) { $0 + $1.days }
            current = step.parent
        }
        return start
    }

    /// Adds a unit at the end of `parent` (or of the year). The first sub-unit takes its parent's
    /// length, so the year keeps its length; later ones copy the unit before them.
    @discardableResult
    func addUnit(under parent: CalendarUnit?, context: ModelContext) -> CalendarUnit {
        let siblings = parent?.sortedChildren ?? topUnits
        let length = siblings.last?.length ?? parent?.length ?? 30
        let unit = CalendarUnit(length: length)
        unit.order = siblings.count
        context.insert(unit)
        unit.calendar = self
        unit.parent = parent
        return unit
    }

    /// The unit holding day `day` (counted from 1) among `siblings`, and the days before it.
    private static func unit(containing day: Int, among siblings: [CalendarUnit]) -> (CalendarUnit, Int)? {
        var offset = 0
        for unit in siblings {
            if day <= offset + unit.days { return (unit, offset) }
            offset += unit.days
        }
        return nil
    }
}

extension CalendarUnit {
    static func inOrder(_ lhs: CalendarUnit, _ rhs: CalendarUnit) -> Bool {
        (lhs.order, lhs.createdAt) < (rhs.order, rhs.createdAt)
    }

    var sortedChildren: [CalendarUnit] {
        (children ?? []).sorted(by: CalendarUnit.inOrder)
    }

    var isDivided: Bool { !(children ?? []).isEmpty }

    /// Its length in days: its own, or its sub-units' together.
    var days: Int {
        isDivided ? sortedChildren.reduce(0) { $0 + $1.days } : max(length, 1)
    }

    var leaves: [CalendarUnit] {
        isDivided ? sortedChildren.flatMap(\.leaves) : [self]
    }

    var depth: Int {
        1 + (sortedChildren.map(\.depth).max() ?? 0)
    }

    /// Its name with those of the units it lies within: "Spring › Rainmonth".
    var path: String {
        var names = [displayName]
        var current = parent
        while let unit = current {
            names.insert(unit.displayName, at: 0)
            current = unit.parent
        }
        return names.joined(separator: " › ")
    }

    var siblings: [CalendarUnit] {
        parent?.sortedChildren ?? calendar?.topUnits ?? [self]
    }

    func canMove(by offset: Int) -> Bool {
        guard let index = siblings.firstIndex(of: self) else { return false }
        return siblings.indices.contains(index + offset)
    }

    /// Moves the unit earlier (negative) or later (positive) among its siblings.
    func move(by offset: Int) {
        var order = siblings
        guard let index = order.firstIndex(of: self), order.indices.contains(index + offset) else { return }
        order.remove(at: index)
        order.insert(self, at: index + offset)
        for (position, unit) in order.enumerated() where unit.order != position {
            unit.order = position
        }
    }
}

/// Where a day falls in a calendar's year.
struct CalendarPosition {
    let dayOfYear: Int
    /// The unit at each level, outermost first, with the day within it. Empty without units.
    let levels: [(unit: CalendarUnit, day: Int)]
}

extension World {
    var sortedCalendars: [WorldCalendar] {
        (calendars ?? []).sorted { $0.createdAt < $1.createdAt }
    }
}
