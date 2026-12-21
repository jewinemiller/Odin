import SwiftData
import SwiftUI

/// The world page's calendars: a card for each, opening its editor, and a button to make one.
struct CalendarsSection: View {
    let world: World

    @Environment(\.modelContext) private var context
    @State private var newCalendar: WorldCalendar?

    var body: some View {
        OdinSectionHeader(title: "Calendars")
        let calendars = world.sortedCalendars
        if calendars.isEmpty {
            Text("Divide this world's years into seasons, months or anything else, then choose a calendar for an age so its events can fall on a day.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(calendars) { calendar in
                NavigationLink(value: calendar) { card(calendar) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete Calendar", systemImage: "trash", role: .destructive) { context.delete(calendar) }
                    }
            }
        }
        Button("Add a Calendar", action: create)
            .buttonStyle(.odinSecondary)
            .frame(maxWidth: 300)
            .frame(maxWidth: .infinity)
            .navigationDestination(item: $newCalendar) { CalendarEditor(calendar: $0) }
    }

    private func card(_ calendar: WorldCalendar) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "calendar")
                    .foregroundStyle(Color.odinGold)
                Text(calendar.displayName)
                    .font(.odinHeadline)
                    .foregroundStyle(calendar.name.trimmed.isEmpty ? Color.odinInkGhost : Color.odinInk)
                Spacer(minLength: 0)
            }
            Text(summary(of: calendar))
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(2, reservesSpace: true)
        }
        .odinCard(padding: 16)
    }

    /// "4 units · 365 days · Used by 2 ages".
    private func summary(of calendar: WorldCalendar) -> String {
        var parts: [String] = []
        let units = calendar.topUnits.count
        if units > 0 { parts.append("\(units) unit\(units == 1 ? "" : "s")") }
        parts.append("\(calendar.yearLength) days")
        let ages = calendar.ages?.count ?? 0
        parts.append(ages == 0 ? "Not used yet" : "Used by \(ages) age\(ages == 1 ? "" : "s")")
        return parts.joined(separator: " · ")
    }

    private func create() {
        let calendar = WorldCalendar()
        context.insert(calendar)
        calendar.world = world
        newCalendar = calendar
    }
}
