import SwiftData
import SwiftUI

/// An event's Lore: what is known about it beyond its account. For now, its linked events,
/// with how each lines up with it in time.
struct LoreSection: View {
    let event: TimelineEvent
    let onOpen: (TimelineEvent) -> Void

    @Environment(\.modelContext) private var context
    @State private var timingLink: EventLink?
    @State private var isLinking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OdinSectionHeader(title: "Lore")
            OdinPanel(title: "Linked Events") {
                linkList
                Button("Link an Event") { isLinking = true }
                    .buttonStyle(.odinSecondary)
            }
        }
        .sheet(item: $timingLink) { link in
            LinkTimingSheet(link: link, event: event) { unlink(link) }
        }
        .sheet(isPresented: $isLinking) {
            LinkEventSheet(event: event) { link(to: $0) }
        }
    }

    @ViewBuilder
    private var linkList: some View {
        let links = event.links.filter { $0.counterpart(of: event) != nil }
        if links.isEmpty {
            Text("No linked events yet. Mention one in the account with !, or link one here.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        ForEach(links) { link in
            if let other = link.counterpart(of: event) {
                LinkedEventRow(link: link, event: event, other: other) {
                    onOpen(other)
                } onEditTiming: {
                    timingLink = link
                }
                .contextMenu { rowMenu(link) }
                OdinHairline()
            }
        }
    }

    @ViewBuilder
    private func rowMenu(_ link: EventLink) -> some View {
        Button("Set Timing", systemImage: "clock") { timingLink = link }
        Button("Unlink", systemImage: "link.badge.minus", role: .destructive) { unlink(link) }
    }

    private func link(to other: TimelineEvent) {
        let link = EventLink()
        context.insert(link)
        link.source = event
        link.target = other
    }

    private func unlink(_ link: EventLink) {
        context.delete(link)
    }
}

// MARK: - Row

private struct LinkedEventRow: View {
    let link: EventLink
    let event: TimelineEvent
    let other: TimelineEvent
    let onOpen: () -> Void
    let onEditTiming: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(other.displayTitle)
                            .font(.odinHeadline)
                            .foregroundStyle(Color.odinInk)
                        Text(placeLine)
                            .font(.odinCaption)
                            .foregroundStyle(Color.odinInkFaded)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(Color.odinInkGhost)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            timingLine
        }
    }

    /// e.g. "The Elder Chronicle · 1066 CE".
    private var placeLine: String {
        [other.timeline?.name ?? "", other.displayDate].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The timing; tap to set or change it.
    private var timingLine: some View {
        let timing = link.timing(seenFrom: event)
        return Button(action: onEditTiming) {
            Label(timing == .unset ? "Set timing" : timing.rowDescription, systemImage: "hourglass")
                .font(.odinCaption)
                .foregroundStyle(timing == .unset ? Color.odinForest : Color.odinGold)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Timing

/// Sets how a linked event lines up with this one in time.
///
/// Across timelines, any span can be recorded. On the same timeline the years already say how far
/// apart events are, so only spans shorter than a year are offered, and saving one moves the linked
/// event into this event's year, placed among its events by their timings.
private struct LinkTimingSheet: View {
    let link: EventLink
    let event: TimelineEvent
    let onUnlink: () -> Void

    @State private var kind: EventLink.TimingKind
    @State private var amount: Int?
    @State private var unit: TimeUnit
    @State private var isConfirmingUnlink = false
    @Environment(\.dismiss) private var dismiss

    init(link: EventLink, event: TimelineEvent, onUnlink: @escaping () -> Void) {
        self.link = link
        self.event = event
        self.onUnlink = onUnlink
        let (kind, span): (EventLink.TimingKind, TimeSpan?) = switch link.storedTiming(seenFrom: event) {
        case .sameTime, .sameYear: (.sameTime, nil)
        case .before(let span): (.before, span)
        case .after(let span): (.after, span)
        case .unset, .earlierAge, .laterAge, .earlierInYear, .laterInYear: (.unset, nil)
        }
        let units = link.crossesTimelines ? TimeUnit.allCases : TimeUnit.withinYear
        _kind = State(initialValue: kind)
        _amount = State(initialValue: span?.amount ?? 1)
        _unit = State(initialValue: span.map(\.unit).flatMap { units.contains($0) ? $0 : nil } ?? units.last ?? .years)
    }

    private var other: TimelineEvent? { link.counterpart(of: event) }

    private var units: [TimeUnit] { link.crossesTimelines ? TimeUnit.allCases : TimeUnit.withinYear }

    /// Whether saving moves the linked event into this event's year.
    private var movesOther: Bool {
        guard !link.crossesTimelines, kind != .unset, let other else { return false }
        return !YearTiming.sharesYear(other, with: event)
    }

    private var otherTitle: String { other?.displayTitle ?? "The linked event" }

    private var needsSpan: Bool { kind == .before || kind == .after }

    /// The time apart, once a positive amount is entered.
    private var span: TimeSpan? {
        guard let amount, amount != 0 else { return nil }
        return TimeSpan(amount: abs(amount), unit: unit)
    }

    private var timing: EventTiming {
        let span = span ?? TimeSpan(amount: 1, unit: unit)
        return switch kind {
        case .unset: .unset
        case .sameTime: .sameTime
        case .before: .before(span)
        case .after: .after(span)
        }
    }

    private var canSave: Bool { !needsSpan || span != nil }

    var body: some View {
        OdinFormSheet(title: "Timing", confirmTitle: "Save", canConfirm: canSave) {
            save()
        } content: {
            Text(explanation)
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Timing", selection: $kind) {
                Text("Not set").tag(EventLink.TimingKind.unset)
                Text("Same time").tag(EventLink.TimingKind.sameTime)
                Text("Before").tag(EventLink.TimingKind.before)
                Text("After").tag(EventLink.TimingKind.after)
            }
            .pickerStyle(.segmented)
            if needsSpan { spanFields }
            Text(sentence)
                .font(.odinBody)
                .foregroundStyle(canSave ? Color.odinInk : Color.odinEmber)
                .fixedSize(horizontal: false, vertical: true)
            if movesOther {
                Text("Saving moves \(otherTitle) to \(event.displayYear), placed among its events to match.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinForest)
                    .fixedSize(horizontal: false, vertical: true)
            }
            unlinkButton
        }
        .presentationDetents([.medium, .large])
    }

    /// e.g. "The Fall of Eld happened 12 years before The Siege of Varn."
    private var sentence: String {
        switch kind {
        case .unset: return "No timing is recorded between \(otherTitle) and \(event.displayTitle)."
        case .sameTime: return "\(otherTitle) happened at the same time as \(event.displayTitle)."
        case .before, .after:
            guard let span else { return "Enter how far apart they happened." }
            let direction = kind == .before ? "before" : "after"
            return "\(otherTitle) happened \(span.description) \(direction) \(event.displayTitle)."
        }
    }

    /// How far apart: an amount and a unit, from hours to years.
    private var spanFields: some View {
        HStack(alignment: .top, spacing: 12) {
            OdinField(label: "How long") {
                OdinYearField(year: $amount, prompt: "1")
            }
            .frame(width: 120)
            OdinField(label: "Unit") {
                Picker("Unit", selection: $unit) {
                    ForEach(units) { unit in
                        Text(unit.title).tag(unit)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var explanation: String {
        if link.crossesTimelines {
            return "These events are on different timelines, so their dates can't be compared. Say how they line up."
        }
        return "Both events are on this timeline, where years already set them apart. Timings shorter than a year place them within the same year."
    }

    /// Records the timing. On a shared timeline, also brings the linked event into this event's
    /// year and puts it in its place there.
    private func save() {
        link.setTiming(timing, seenFrom: event)
        guard !link.crossesTimelines, kind != .unset, let other else { return }
        other.align(with: event)
    }

    private var unlinkButton: some View {
        Button("Unlink These Events", role: .destructive) { isConfirmingUnlink = true }
            .font(.odinLabel)
            .foregroundStyle(Color.odinEmber)
            .padding(.top, 8)
            .confirmationDialog("Unlink these events?", isPresented: $isConfirmingUnlink, titleVisibility: .visible) {
                Button("Unlink", role: .destructive) {
                    dismiss()
                    onUnlink()
                }
            }
    }
}

// MARK: - Linking

/// Picks an event from anywhere in the world to link to.
private struct LinkEventSheet: View {
    let event: TimelineEvent
    let onPick: (TimelineEvent) -> Void

    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    /// Events not yet linked, matching the search by title.
    private var candidates: [TimelineEvent] {
        let all = event.timeline?.world?.allEvents ?? []
        let search = query.trimmed.lowercased()
        return all.filter { other in
            other != event && event.link(with: other) == nil
                && (search.isEmpty || other.displayTitle.lowercased().contains(search))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    OdinField(label: "Search") {
                        TextField("Event name", text: $query)
                            .odinTextInput()
                    }
                    results
                }
                .padding(OdinMetrics.screenPadding)
                .odinReadableWidth(560)
            }
            .odinBackground()
            .navigationTitle("Link an Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        let events = candidates
        if events.isEmpty {
            Text(query.trimmed.isEmpty ? "Every other event in this world is already linked." : "No event matches “\(query.trimmed)”.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        VStack(spacing: 0) {
            ForEach(events) { other in
                Button {
                    onPick(other)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(other.displayTitle)
                            .font(.odinHeadline)
                            .foregroundStyle(Color.odinInk)
                        Text([other.timeline?.name ?? "", other.displayDate].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.odinCaption)
                            .foregroundStyle(Color.odinInkFaded)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                OdinHairline()
            }
        }
    }
}
