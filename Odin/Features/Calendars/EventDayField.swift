import SwiftData
import SwiftUI

/// The day an event fell on, in its age's calendar: a unit and the day within it when the
/// calendar has units, else the day of the year. Empty means only the year is known.
struct EventDayField: View {
    let event: TimelineEvent
    let calendar: WorldCalendar

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            OdinField(label: "Day") {
                if calendar.leaves.isEmpty { dayOfYearField } else { unitAndDayFields }
            }
            Text(reading)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
    }

    private var reading: String {
        guard let day = event.calendarDay else { return "Optional: leave empty if only the year is known." }
        return "Reads “\(calendar.write(day: day, year: event.displayYear))”"
    }

    // MARK: Day of the year

    private var dayOfYearField: some View {
        HStack(spacing: 6) {
            OdinYearField(year: Binding(
                get: { event.calendarDay },
                set: { event.setDay($0.map { min(max($0, 1), calendar.yearLength) }) }
            ), prompt: "Day of the year")
            Text("of \(calendar.yearLength)")
                .foregroundStyle(Color.odinInkFaded)
                .fixedSize()
        }
    }

    // MARK: Unit and day

    private var position: CalendarPosition? {
        event.calendarDay.map(calendar.position(ofDay:))
    }

    private var leaf: CalendarUnit? {
        position?.levels.last?.unit
    }

    private var unitAndDayFields: some View {
        HStack(spacing: 10) {
            Picker("Unit", selection: Binding(get: { leaf }, set: choose)) {
                Text("No day").tag(CalendarUnit?.none)
                ForEach(calendar.leaves) { unit in
                    Text(unit.path).tag(Optional(unit))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            if let leaf {
                OdinYearField(year: Binding(
                    get: { position?.levels.last?.day },
                    set: { day in if let day { event.setDay(calendar.dayOfYear(day, in: leaf)) } }
                ), prompt: "Day")
                .frame(width: 52)
                .id(leaf.id)
                Text("of \(leaf.days)")
                    .foregroundStyle(Color.odinInkFaded)
                    .fixedSize()
            }
        }
    }

    /// Moves to another unit, keeping the day within it where it can.
    private func choose(_ unit: CalendarUnit?) {
        guard let unit else {
            event.setDay(nil)
            return
        }
        event.setDay(calendar.dayOfYear(position?.levels.last?.day ?? 1, in: unit))
    }
}
