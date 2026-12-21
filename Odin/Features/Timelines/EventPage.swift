import SwiftData
import SwiftUI

/// Opens an event as its own page, optionally straight into editing (as a new event does).
struct EventRoute: Hashable {
    let event: TimelineEvent
    var startsEditing = false
}

/// An event's page as pushed onto the navigation stack: read by default, with Edit in the top right.
/// Following a link inside it pushes the linked event, so Back returns here.
struct EventScreen: View {
    let event: TimelineEvent

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing: Bool
    @State private var hasValidYear = true

    init(event: TimelineEvent, startsEditing: Bool = false) {
        self.event = event
        _isEditing = State(initialValue: startsEditing)
    }

    var body: some View {
        EventPage(event: event, isEditing: $isEditing, hasValidYear: $hasValidYear) {
            dismiss()
            context.delete(event)
        }
        .odinBackground()
        .navigationTitle(event.timeline?.name ?? "Event")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EventEditButton(isEditing: $isEditing, canFinish: hasValidYear)
            }
        }
    }
}

/// The body of an event page, used full screen on a phone and in the side panel when unfolded.
/// It owns its scroll view so that `!` suggestions can sit just above the keyboard.
struct EventPage: View {
    let event: TimelineEvent
    @Binding var isEditing: Bool
    @Binding var hasValidYear: Bool
    let onDelete: () -> Void

    @State private var linkedEvent: TimelineEvent?
    @State private var accountSelection: TextSelection?
    /// The names the account mentioned when editing began; nil when not editing.
    @State private var mentionsBeforeEditing: Set<String>?

    private var world: World? { event.timeline?.world }

    var body: some View {
        ScrollView {
            content
                .padding(OdinMetrics.screenPadding)
                .odinReadableWidth(720)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { suggestions }
        .navigationDestination(item: $linkedEvent) { EventScreen(event: $0) }
        .onAppear { if isEditing { beginEditing() } }
        .onChange(of: isEditing) { _, editing in
            editing ? beginEditing() : finishEditing()
        }
        // Also covers leaving mid-edit: going Back, or picking another event in the side panel.
        .onDisappear(perform: finishEditing)
    }

    @ViewBuilder
    private var content: some View {
        if isEditing {
            EventEditorForm(
                event: event,
                hasValidYear: $hasValidYear,
                accountSelection: $accountSelection,
                onDelete: onDelete
            )
        } else {
            EventReadView(event: event) { linkedEvent = $0 }
        }
    }

    // MARK: Mentions

    /// The `!name` being typed in the Account field, if any.
    private var activeToken: EventReferences.Token? {
        guard isEditing, let selection = accountSelection,
              case .selection(let range) = selection.indices, range.isEmpty
        else { return nil }
        return EventReferences.activeToken(in: event.summary, at: range.lowerBound)
    }

    @ViewBuilder
    private var suggestions: some View {
        if let token = activeToken, let world {
            ReferenceSuggestionBar(
                query: token.query,
                matches: EventReferences.matches(for: token.query, in: world, excluding: event)
            ) { complete(token, with: $0) }
        }
    }

    private func complete(_ token: EventReferences.Token, with target: TimelineEvent) {
        let result = EventReferences.complete(token, with: target, in: event.summary)
        event.summary = result.text
        accountSelection = TextSelection(insertionPoint: result.cursor)
    }

    private func beginEditing() {
        mentionsBeforeEditing = Set(EventReferences.mentionedNames(in: event.summary))
    }

    /// Settles the event's reference name and links once an edit ends. Runs once per edit.
    private func finishEditing() {
        accountSelection = nil
        guard let earlierNames = mentionsBeforeEditing else { return }
        mentionsBeforeEditing = nil
        EventReferences.commitName(of: event)
        event.syncMentionLinks(newSince: earlierNames)
    }
}

// MARK: - Reading

/// View mode: the event as a page of the chronicle.
private struct EventReadView: View {
    let event: TimelineEvent
    let onOpenLink: (TimelineEvent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if event.isTurningPoint { TurningPointBadge() }
                Text(event.displayDate)
                    .odinEngraved(.odinSmallLabel, tracking: 1.5)
                    .foregroundStyle(Color.odinGold)
            }
            Text(event.displayTitle)
                .font(.odinPageTitle)
                .foregroundStyle(event.title.isEmpty ? Color.odinInkGhost : Color.odinInk)
                .fixedSize(horizontal: false, vertical: true)
            if let place = placeLine {
                Text(place)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            OrnamentDivider().padding(.vertical, 6)
            account
            LoreSection(event: event, onOpen: onOpenLink)
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// e.g. "The Reckoning of the March · The Third Age".
    private var placeLine: String? {
        let parts = [event.timeline?.name, event.age?.displayName].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var account: some View {
        if event.summary.trimmed.isEmpty {
            Text("No account has been written yet. Tap Edit to begin it.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkGhost)
        } else {
            ReferenceText(text: event.summary, world: event.timeline?.world, onOpen: onOpenLink)
        }
    }
}

/// An account with its `!name` mentions shown as links titled with the event's name.
/// Mentions of events that no longer exist stay as typed, faded.
private struct ReferenceText: View {
    let text: String
    let world: World?
    let onOpen: (TimelineEvent) -> Void

    var body: some View {
        Text(attributed)
            .font(.odinBody)
            .foregroundStyle(Color.odinInk)
            .lineSpacing(4)
            .tint(.odinForest)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                guard let event = EventReferences.event(linkedBy: url, in: world) else { return .discarded }
                onOpen(event)
                return .handled
            })
    }

    private var attributed: AttributedString {
        EventReferences.segments(in: text).reduce(into: AttributedString()) { result, segment in
            switch segment {
            case .text(let string):
                result += AttributedString(string)
            case .reference(let name):
                result += mention(name)
            }
        }
    }

    private func mention(_ name: String) -> AttributedString {
        guard let world, let target = EventReferences.event(named: name, in: world) else {
            var missing = AttributedString("!\(name)")
            missing.foregroundColor = .odinInkGhost
            return missing
        }
        var link = AttributedString(target.displayTitle)
        link.link = EventReferences.url(for: target)
        link.underlineStyle = Text.LineStyle(pattern: .solid, color: .odinGold)
        return link
    }
}

// MARK: - Suggestions

/// The events a `!` mention could mean, in a strip resting on the keyboard. Tapping one completes the mention.
private struct ReferenceSuggestionBar: View {
    let query: String
    let matches: [TimelineEvent]
    let onChoose: (TimelineEvent) -> Void

    var body: some View {
        Group {
            if matches.isEmpty {
                Text(query.isEmpty ? "No other named events in this world yet." : "No event matches !\(query)")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, OdinMetrics.screenPadding)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(matches) { event in
                            Button { onChoose(event) } label: { SuggestionChip(event: event) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, OdinMetrics.screenPadding)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(height: 60)
        .frame(maxWidth: .infinity)
        .background(Color.odinVellum)
        .overlay(alignment: .top) {
            VStack(spacing: 2) {
                Rectangle().fill(Color.odinGold.opacity(0.7)).frame(height: 1)
                Rectangle().fill(Color.odinGold.opacity(0.35)).frame(height: 0.5)
            }
        }
    }
}

private struct SuggestionChip: View {
    let event: TimelineEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(event.displayTitle)
                .font(.odinLabel)
                .foregroundStyle(Color.odinInk)
            Text([event.timeline?.name, event.displayYear].compactMap { $0 }.joined(separator: " · "))
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.odinParchment, in: .rect(cornerRadius: OdinMetrics.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                .strokeBorder(Color.odinGold.opacity(0.5), lineWidth: 0.75)
        )
    }
}
