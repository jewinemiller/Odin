import Foundation

/// How a calendar writes a day. A format is text with tokens in braces:
/// - `{year}`: the year as its age writes it ("1066 CE").
/// - `{day of year}`, `{nth day of year}`: "257", "257th".
/// - `{unit}`, `{day of unit}`, `{nth day of unit}`: the smallest unit the day falls in, and the
///   day within it ("December", "25", "25th").
/// - `{unit 1}`, `{day of unit 1}`, `{nth day of unit 1}`, `{unit 2}`, …: the same for the unit at
///   one level, 1 being the year's own units (a season, where seasons hold months).
/// Anything else in braces is left as typed.
enum CalendarFormat {
    static func defaultFormat(for calendar: WorldCalendar) -> String {
        calendar.topUnits.isEmpty ? "Day {day of year}" : "{unit} {day of unit}"
    }

    /// The format a calendar uses: its own, or the default.
    static func template(of calendar: WorldCalendar) -> String {
        calendar.dateFormat.trimmed.isEmpty ? defaultFormat(for: calendar) : calendar.dateFormat
    }

    static func mentionsYear(_ template: String) -> Bool {
        template.lowercased().contains("{year}")
    }

    /// Fills in the tokens of `template` for a day.
    static func format(_ template: String, position: CalendarPosition, year: String) -> String {
        var result = ""
        var cursor = template.startIndex
        for match in template.matches(of: /\{([^{}]*)\}/) {
            result += template[cursor..<match.range.lowerBound]
            result += value(of: String(match.output.1), position: position, year: year) ?? String(template[match.range])
            cursor = match.range.upperBound
        }
        result += template[cursor...]
        return result
    }

    /// The tokens the calendar editor offers, with what each stands for.
    static func tokens(for calendar: WorldCalendar) -> [(label: String, token: String)] {
        var tokens: [(label: String, token: String)] = [("Year", "{year}"), ("Day of year", "{day of year}"), ("Day of year (1st)", "{nth day of year}")]
        guard calendar.depth > 0 else { return tokens }
        tokens += [("Unit", "{unit}"), ("Day of unit", "{day of unit}"), ("Day of unit (1st)", "{nth day of unit}")]
        guard calendar.depth > 1 else { return tokens }
        for level in 1..<calendar.depth {
            tokens += [("Level \(level) unit", "{unit \(level)}"), ("Day of level \(level)", "{day of unit \(level)}"), ("Day of level \(level) (1st)", "{nth day of unit \(level)}")]
        }
        return tokens
    }

    /// "1st", "2nd", "3rd", "4th", "11th", "21st", …
    static func ordinal(_ number: Int) -> String {
        let tens = abs(number) % 100
        let suffix: String
        if (11...13).contains(tens) {
            suffix = "th"
        } else {
            switch abs(number) % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(number)\(suffix)"
    }

    private static func value(of token: String, position: CalendarPosition, year: String) -> String? {
        var words = token.lowercased().split(separator: " ").map(String.init)
        if words == ["year"] { return year }
        let isOrdinal = words.first == "nth"
        if isOrdinal { words.removeFirst() }
        func number(_ value: Int) -> String { isOrdinal ? ordinal(value) : "\(value)" }
        if words == ["day", "of", "year"] { return number(position.dayOfYear) }
        var level = position.levels.count
        if let last = words.last, let explicit = Int(last) {
            level = explicit
            words.removeLast()
        }
        let entry = position.levels.indices.contains(level - 1) ? position.levels[level - 1] : nil
        switch words {
        case ["unit"]: return entry?.unit.displayName ?? ""
        case ["day", "of", "unit"]: return entry.map { number($0.day) } ?? ""
        default: return nil
        }
    }
}

extension WorldCalendar {
    /// How day `day` of a year is written, the year written as `year` ("1066 CE"). A format
    /// without `{year}` is written after the year: "1066 CE · December 25".
    func write(day: Int, year: String) -> String {
        let template = CalendarFormat.template(of: self)
        let text = CalendarFormat.format(template, position: position(ofDay: day), year: year)
        return CalendarFormat.mentionsYear(template) ? text : "\(year) · \(text)"
    }

    /// The day alone, as the format writes it, with a stand-in year.
    func sample(day: Int) -> String {
        CalendarFormat.format(CalendarFormat.template(of: self), position: position(ofDay: day), year: "Year 1")
    }
}
