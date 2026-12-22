import SwiftData
import SwiftUI

/// The events (`!`), locations (`#`) or characters, groups and factions (`@`) a mention being
/// typed could mean, in a
/// strip resting on the keyboard; tapping one completes the mention. Put it in a `.safeAreaInset(edge: .bottom)` of
/// the page's scroll view, watching one text field's text and cursor.
struct MentionSuggestions: View {
    @Binding var text: String
    @Binding var selection: TextSelection?
    let world: World?
    /// What is being edited, so it isn't offered as a mention of itself.
    var excluding: MentionTarget? = nil

    private var token: References.Token? {
        guard let selection, case .selection(let range) = selection.indices, range.isEmpty else { return nil }
        return References.activeToken(in: text, at: range.lowerBound)
    }

    var body: some View {
        if let token, let world {
            SuggestionBar(message: emptyMessage(for: token), suggestions: suggestions(for: token, in: world)) {
                complete(token, with: $0)
            }
        }
    }

    private func suggestions(for token: References.Token, in world: World) -> [Suggestion] {
        switch token.kind {
        case .event:
            var excludedEvent: TimelineEvent?
            if case .event(let event) = excluding { excludedEvent = event }
            return EventReferences.matches(for: token.query, in: world, excluding: excludedEvent).map { event in
                let detail = [event.timeline?.name, event.displayYear].compactMap { $0 }.joined(separator: " · ")
                return Suggestion(id: event.persistentModelID, name: event.referenceName, title: event.headline, detail: detail)
            }
        case .location, .person:
            var excludedEntity: Entity?
            if case .entity(let entity) = excluding { excludedEntity = entity }
            return EntityReferences.matches(for: token.query, kind: token.kind, in: world, excluding: excludedEntity).map { entity in
                Suggestion(id: entity.persistentModelID, name: entity.referenceName, title: entity.displayName, detail: detail(of: entity))
            }
        }
    }

    /// For a location its type and what it lies within ("City · Within Eldmark"); for a character
    /// their folk; for a group or faction what it is ("Faction · Merchant guild").
    private func detail(of entity: Entity) -> String {
        switch entity.kind {
        case .location:
            let within = entity.containers.first.map { "Within \($0.displayName)" } ?? ""
            let parts = [entity.leadDetail, within].filter { !$0.isEmpty }
            return parts.isEmpty ? entity.kind.title : parts.joined(separator: " · ")
        case .character:
            return entity.descriptor
        case .group, .faction:
            return entity.kindAndDescriptor
        }
    }

    private func emptyMessage(for token: References.Token) -> String {
        let noun = token.kind == .location ? "location" : "event"
        if token.kind == .person {
            guard !token.query.isEmpty else { return "No one yet. Type a name to create a character." }
            return "\(token.kind.sigil)\(token.query) will become a new character when you finish."
        }
        guard !token.query.isEmpty else { return "No named \(noun)s in this world yet." }
        return "No \(noun) matches \(token.kind.sigil)\(token.query)"
    }

    private func complete(_ token: References.Token, with name: String) {
        let result = References.complete(token, with: name, in: text)
        text = result.text
        selection = TextSelection(insertionPoint: result.cursor)
    }
}

/// One thing a mention could mean.
private struct Suggestion: Identifiable {
    let id: PersistentIdentifier
    /// The reference name the mention will use.
    let name: String
    let title: String
    let detail: String
}

private struct SuggestionBar: View {
    let message: String
    let suggestions: [Suggestion]
    let onChoose: (String) -> Void

    var body: some View {
        Group {
            if suggestions.isEmpty {
                Text(message)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, OdinMetrics.screenPadding)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions) { suggestion in
                            Button { onChoose(suggestion.name) } label: { chip(suggestion) }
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

    private func chip(_ suggestion: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(suggestion.title)
                .font(.odinLabel)
                .foregroundStyle(Color.odinInk)
            Text(suggestion.detail)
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
