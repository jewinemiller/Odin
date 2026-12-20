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
        if link.crossesTimelines {
            Button("Set Timing", systemImage: "clock") { timingLink = link }
        }
        if !link.isFromMention {
            Button("Unlink", systemImage: "link.badge.minus", role: .destructive) { unlink(link) }
        }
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

    /// e.g. "The Elder Chronicle · 1066 CE · from the account".
    private var placeLine: String {
        var parts = [other.timeline?.name ?? "", other.displayDate].filter { !$0.isEmpty }
        if link.isFromMention { parts.append("from the account") }
        return parts.joined(separator: " · ")
    }

    /// The timing, which can be changed when the events are on different timelines.
    @ViewBuilder
    private var timingLine: some View {
        let timing = link.timing(seenFrom: event)
        if link.crossesTimelines {
            Button(action: onEditTiming) {
                Label(timing == .unset ? "Set timing" : timing.rowDescription, systemImage: "hourglass")
                    .font(.odinCaption)
                    .foregroundStyle(timing == .unset ? Color.odinForest : Color.odinGold)
            }
            .buttonStyle(.plain)
        } else {
            Label(timing.rowDescription, systemImage: "hourglass")
                .font(.odinCaption)
                .foregroundStyle(Color.odinGold)
        }
    }
}

// MARK: - Timing

/// Sets how a linked event on another timeline lines up with this one.
private struct LinkTimingSheet: View {
    let link: EventLink
    let event: TimelineEvent
    let onUnlink: () -> Void

    @State private var kind: EventLink.TimingKind
    @State private var years: Int?
    @State private var isConfirmingUnlink = false
    @Environment(\.dismiss) private var dismiss

    init(link: EventLink, event: TimelineEvent, onUnlink: @escaping () -> Void) {
        self.link = link
        self.event = event
        self.onUnlink = onUnlink
        let timing = link.storedTiming(seenFrom: event)
        switch timing {
        case .sameTime, .sameYear:
            _kind = State(initialValue: .sameTime)
            _years = State(initialValue: 1)
        case .before(let count):
            _kind = State(initialValue: .before)
            _years = State(initialValue: count)
        case .after(let count):
            _kind = State(initialValue: .after)
            _years = State(initialValue: count)
        case .unset, .earlierAge, .laterAge, .earlierInYear, .laterInYear:
            _kind = State(initialValue: .unset)
            _years = State(initialValue: 1)
        }
    }

    private var otherTitle: String { link.counterpart(of: event)?.displayTitle ?? "The linked event" }

    private var needsYears: Bool { kind == .before || kind == .after }

    private var yearCount: Int? { years.map(abs).flatMap { $0 > 0 ? $0 : nil } }

    private var timing: EventTiming {
        switch kind {
        case .unset: .unset
        case .sameTime: .sameTime
        case .before: .before(years: yearCount ?? 1)
        case .after: .after(years: yearCount ?? 1)
        }
    }

    private var canSave: Bool { !needsYears || yearCount != nil }

    var body: some View {
        OdinFormSheet(title: "Timing", confirmTitle: "Save", canConfirm: canSave) {
            link.setTiming(timing, seenFrom: event)
        } content: {
            Text("These events are on different timelines, so their years can't be compared. Say how they line up.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
            Picker("Timing", selection: $kind) {
                Text("Not set").tag(EventLink.TimingKind.unset)
                Text("Same time").tag(EventLink.TimingKind.sameTime)
                Text("Before").tag(EventLink.TimingKind.before)
                Text("After").tag(EventLink.TimingKind.after)
            }
            .pickerStyle(.segmented)
            if needsYears {
                OdinField(label: "Years apart") {
                    OdinYearField(year: $years, prompt: "1")
                }
                .frame(maxWidth: 160)
            }
            Text(sentence)
                .font(.odinBody)
                .foregroundStyle(canSave ? Color.odinInk : Color.odinEmber)
                .fixedSize(horizontal: false, vertical: true)
            if !link.isFromMention { unlinkButton }
        }
        .presentationDetents([.medium, .large])
    }

    /// e.g. "The Fall of Eld happened 12 years before The Siege of Varn."
    private var sentence: String {
        switch kind {
        case .unset: return "No timing is recorded between \(otherTitle) and \(event.displayTitle)."
        case .sameTime: return "\(otherTitle) happened at the same time as \(event.displayTitle)."
        case .before, .after:
            guard let yearCount else { return "Enter how many years apart they happened." }
            let direction = kind == .before ? "before" : "after"
            return "\(otherTitle) happened \(EventTiming.years(yearCount)) \(direction) \(event.displayTitle)."
        }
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
