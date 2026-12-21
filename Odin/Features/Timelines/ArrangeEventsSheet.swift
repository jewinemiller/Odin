import SwiftData
import SwiftUI

/// Puts events that share a year into the order they happened. Each year with more than one
/// event is a section; drag the handles to reorder within it. Years themselves are changed by
/// editing an event. Events timed against each other keep that order: one dragged out of step
/// returns to where its timing puts it.
struct ArrangeEventsSheet: View {
    let timeline: Timeline

    @Environment(\.dismiss) private var dismiss

    /// Each shared year, with the age it belongs to (for its heading).
    private var groups: [YearGroup] {
        timeline.sortedAges.flatMap { age in
            age.sharedYears.map { YearGroup(age: age, events: $0) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    emptyMessage
                } else {
                    list
                }
            }
            .odinBackground()
            .navigationTitle("Arrange Events")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var list: some View {
        List {
            Section {
                Text("Drag events into the order they happened within each year. Events timed against each other keep the order their timing gives.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .listRowBackground(Color.clear)
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.events) { event in
                        ArrangeRow(event: event)
                            .listRowBackground(Color.odinVellum)
                    }
                    .onMove { from, to in move(group, from: from, to: to) }
                } header: {
                    Text(header(for: group))
                        .odinEngraved(.odinSmallLabel, tracking: 1.5)
                        .foregroundStyle(Color.odinGold)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
    }

    private var emptyMessage: some View {
        VStack(spacing: 10) {
            OdinEmblem(size: 72, color: .odinGold.opacity(0.8))
            Text("Nothing to arrange")
                .font(.odinTitle)
                .foregroundStyle(Color.odinInk)
            Text("Events can be arranged once two or more of them share a year.")
                .font(.odinBody)
                .foregroundStyle(Color.odinInkFaded)
                .multilineTextAlignment(.center)
        }
        .padding(OdinMetrics.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// e.g. "1066 CE", or "1066 CE · The Third Age" when the timeline has several ages.
    private func header(for group: YearGroup) -> String {
        let year = group.age.formatYear(group.events[0].year)
        return timeline.sortedAges.count > 1 ? "\(year) · \(group.age.displayName)" : year
    }

    private func move(_ group: YearGroup, from source: IndexSet, to destination: Int) {
        var events = group.events
        let moved = source.map { events[$0] }
        events.move(fromOffsets: source, toOffset: destination)
        TimelineEvent.renumber(events)
        moved.forEach(YearTiming.correct)
    }
}

private struct YearGroup: Identifiable {
    let age: TimelineAge
    let events: [TimelineEvent]

    var id: String { "\(age.id)-\(events[0].year)" }
}

private struct ArrangeRow: View {
    let event: TimelineEvent

    var body: some View {
        HStack(spacing: 10) {
            if event.isTurningPoint {
                Diamond().fill(Color.odinGold).frame(width: 8, height: 8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(event.displayTitle)
                    .font(.odinHeadline)
                    .foregroundStyle(event.title.isEmpty ? Color.odinInkGhost : Color.odinInk)
                if !event.dateDetail.isEmpty {
                    Text(event.dateDetail)
                        .font(.odinCaption)
                        .foregroundStyle(Color.odinInkFaded)
                }
                if let timingNote {
                    Label(timingNote, systemImage: "hourglass")
                        .font(.odinCaption)
                        .foregroundStyle(Color.odinGold)
                }
            }
        }
        .padding(.vertical, 2)
    }

    /// The first timing that ties this event to another in its year, e.g. "3 days after The Fall of Eld".
    private var timingNote: String? {
        for link in event.links {
            guard let other = link.counterpart(of: event), YearTiming.sharesYear(event, with: other) else { continue }
            let timing = link.storedTiming(seenFrom: other)
            guard timing.signedHours != nil else { continue }
            return "\(timing.description) \(other.displayTitle)"
        }
        return nil
    }
}
