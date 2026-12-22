import SwiftUI

/// The events whose accounts mention an entity, in timeline order, each with its headline and
/// date; tap one to open it.
struct MentionedInPanel: View {
    let entity: Entity

    var body: some View {
        OdinPanel(title: "Mentioned In") {
            let events = entity.mentioningEvents
            if events.isEmpty {
                Text(emptyMessage)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            ForEach(events) { event in
                NavigationLink(value: EventRoute(event: event)) { EventDateRow(event: event, title: event.headline) }
                    .buttonStyle(.plain)
            }
        }
    }

    /// "No event mentions this yet. Write @bob in an event's account to list it here."
    private var emptyMessage: String {
        let none = "No event mentions \(entity.kind == .character ? "them" : "this") yet."
        guard let sigil = entity.kind.mentionKind?.sigil, !entity.referenceName.isEmpty else { return none }
        return "\(none) Write \(String(sigil) + entity.referenceName) in an event's account to list it here."
    }
}
