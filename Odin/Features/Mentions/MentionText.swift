import SwiftData
import SwiftUI

/// Free text with its `!event`, `#location` and `@character` mentions shown as links named after what they point
/// to, paragraph by paragraph. Mentions of things no longer in the world stay as typed, faded.
struct MentionText: View {
    let text: String
    let world: World?
    let onOpen: (MentionTarget) -> Void

    private var paragraphs: [String] {
        text.components(separatedBy: "\n").map(\.trimmed).filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                Text(attributed(paragraph))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.odinBody)
        .foregroundStyle(Color.odinInk)
        .lineSpacing(4)
        .tint(.odinForest)
        .environment(\.openURL, OpenURLAction { url in
            guard let target = References.target(linkedBy: url, in: world) else { return .discarded }
            onOpen(target)
            return .handled
        })
    }

    private func attributed(_ paragraph: String) -> AttributedString {
        References.segments(in: paragraph).reduce(into: AttributedString()) { result, segment in
            switch segment {
            case .text(let string):
                result += AttributedString(string)
            case .mention(let kind, let name):
                result += mention(kind, name)
            }
        }
    }

    private func mention(_ kind: MentionKind, _ name: String) -> AttributedString {
        guard let target = References.target(of: kind, named: name, in: world) else {
            var missing = AttributedString("\(kind.sigil)\(name)")
            missing.foregroundColor = .odinInkGhost
            return missing
        }
        var link = AttributedString(target.title)
        link.link = References.url(for: target)
        link.underlineStyle = Text.LineStyle(pattern: .solid, color: .odinGold)
        return link
    }
}

extension View {
    /// Pushes the page a followed mention points to: an event's, a location's or a character's.
    func mentionDestination(_ target: Binding<MentionTarget?>) -> some View {
        navigationDestination(item: target) { target in
            switch target {
            case .event(let event): EventScreen(event: event)
            case .entity(let entity): EntityScreen(entity: entity)
            }
        }
    }
}
