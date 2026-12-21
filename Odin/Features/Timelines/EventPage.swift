import SwiftData
import SwiftUI

/// Opens an event as its own page, optionally straight into editing (as a new event does).
struct EventRoute: Hashable {
    let event: TimelineEvent
    var startsEditing = false
}

/// An event's page as pushed onto the navigation stack: read by default, with Edit in the top right.
/// Following a link inside it pushes the linked event or location, so Back returns here.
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
                OdinEditToggle(isEditing: $isEditing, canFinish: hasValidYear)
            }
        }
    }
}

/// The body of an event page, used full screen on a phone and in the side panel when unfolded.
/// It owns its scroll view so that mention suggestions can sit just above the keyboard.
struct EventPage: View {
    let event: TimelineEvent
    @Binding var isEditing: Bool
    @Binding var hasValidYear: Bool
    let onDelete: () -> Void

    @Environment(\.modelContext) private var context
    @State private var opened: MentionTarget?
    @State private var accountSelection: TextSelection?
    /// What the account mentioned when editing began; nil when not editing.
    @State private var mentionsBeforeEditing: MentionSnapshot?

    private var world: World? { event.timeline?.world }

    var body: some View {
        ScrollView {
            content
                .padding(OdinMetrics.screenPadding)
                .odinReadableWidth(720)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { suggestions }
        .mentionDestination($opened)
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
            EventReadView(event: event) { opened = $0 }
        }
    }

    // MARK: Mentions

    @ViewBuilder
    private var suggestions: some View {
        if isEditing {
            MentionSuggestions(
                text: Binding(get: { event.summary }, set: { event.summary = $0 }),
                selection: $accountSelection,
                world: world,
                excluding: .event(event)
            )
        }
    }

    private func beginEditing() {
        mentionsBeforeEditing = MentionSnapshot(of: event.summary)
    }

    /// Settles the event's reference name and links, and creates newly mentioned characters, once
    /// an edit ends. Runs once per edit.
    private func finishEditing() {
        accountSelection = nil
        guard let earlier = mentionsBeforeEditing else { return }
        mentionsBeforeEditing = nil
        EventReferences.commitName(of: event)
        event.syncMentionLinks(newSince: earlier.names(.event))
        if let world {
            EntityReferences.createMentionedCharacters(in: event.summary, newSince: earlier.names(.character), world: world, context: context)
        }
    }
}

// MARK: - Reading

/// View mode: the event as a page of the chronicle.
private struct EventReadView: View {
    let event: TimelineEvent
    let onOpen: (MentionTarget) -> Void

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
            if let subject = event.subject { subjectLink(subject) }
            OrnamentDivider().padding(.vertical, 6)
            account
            LoreSection(event: event) { onOpen(.event($0)) }
                .padding(.top, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Back to the character, group, faction or location this is an important date of.
    private func subjectLink(_ subject: Entity) -> some View {
        Button { onOpen(.entity(subject)) } label: {
            HStack(spacing: 6) {
                Image(systemName: subject.kind.systemImage)
                Text("An important date of \(subject.displayName)")
                Image(systemName: "chevron.right")
                    .font(.caption2)
            }
            .font(.odinCaption)
            .foregroundStyle(Color.odinForest)
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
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
            MentionText(text: event.summary, world: event.timeline?.world, onOpen: onOpen)
        }
    }
}
