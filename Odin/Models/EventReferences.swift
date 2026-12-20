import Foundation

/// Links between events. An account can mention any event in the same world as `!reference-name`:
/// the event's title in lowercase, words joined by dashes, with `-2`, `-3`, … added to later events
/// that share a title. Names are stored on the event, so deleting one event never renumbers another.
enum EventReferences {
    /// A run of an account: plain text, or a mention of another event.
    enum Segment {
        case text(String)
        case reference(String)
    }

    /// The `!name` being typed just before the cursor, which suggestions will replace.
    struct Token: Equatable {
        let range: Range<String.Index>
        /// What has been typed after the `!` so far; may be empty.
        let query: String
    }

    private static let urlScheme = "odin-event"

    // MARK: Names

    /// "The Battle of Ford-Crossing" → "the-battle-of-ford-crossing". Punctuation is dropped.
    static func slug(for title: String) -> String {
        title.lowercased()
            .split { $0.isWhitespace || $0 == "-" }
            .map { $0.filter(isNameCharacter) }
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    /// The name the event would have, given the names other events in the world already hold.
    static func uniqueName(for event: TimelineEvent, in world: World) -> String {
        let base = slug(for: event.title)
        guard !base.isEmpty else { return "" }
        let taken = Set(world.allEvents.filter { $0 != event }.map(\.referenceName))
        guard taken.contains(base) else { return base }
        var index = 2
        while taken.contains("\(base)-\(index)") { index += 1 }
        return "\(base)-\(index)"
    }

    /// Updates the event's reference name after its title is edited, and rewrites every mention of
    /// the old name across the world so links keep working. A title that still gives the same name
    /// keeps its current one, number included.
    static func commitName(of event: TimelineEvent) {
        guard let world = event.timeline?.world else { return }
        let old = event.referenceName
        let base = slug(for: event.title)
        guard !isName(old, derivedFrom: base) else { return }
        let new = uniqueName(for: event, in: world)
        event.referenceName = new
        guard !old.isEmpty, !new.isEmpty else { return }
        for other in world.allEvents where other.summary.contains("!\(old)") {
            other.summary = rewrite(other.summary, from: old, to: new)
        }
    }

    /// Whether `name` is `base` itself or `base` with a duplicate number.
    private static func isName(_ name: String, derivedFrom base: String) -> Bool {
        guard !base.isEmpty else { return name.isEmpty }
        if name == base { return true }
        guard name.hasPrefix(base + "-") else { return false }
        let suffix = name.dropFirst(base.count + 1)
        return !suffix.isEmpty && suffix.allSatisfy(\.isNumber)
    }

    // MARK: Reading accounts

    /// Splits an account into text and `!name` mentions. A `!` straight after a letter or number
    /// ("Hail!") is punctuation, not a mention.
    static func segments(in text: String) -> [Segment] {
        var segments: [Segment] = []
        var cursor = text.startIndex
        for match in text.matches(of: /!([\p{L}\p{N}]+(?:-[\p{L}\p{N}]+)*)/) {
            guard startsMention(at: match.range.lowerBound, in: text) else { continue }
            if cursor < match.range.lowerBound {
                segments.append(.text(String(text[cursor..<match.range.lowerBound])))
            }
            segments.append(.reference(String(match.output.1).lowercased()))
            cursor = match.range.upperBound
        }
        if cursor < text.endIndex { segments.append(.text(String(text[cursor...]))) }
        return segments
    }

    /// The account with each mention replaced by the event's title, for previews. Unknown names stay as typed.
    static func plainText(_ text: String, in world: World?) -> String {
        segments(in: text).map { segment in
            switch segment {
            case .text(let string): string
            case .reference(let name): world.flatMap { event(named: name, in: $0) }?.displayTitle ?? "!\(name)"
            }
        }
        .joined()
    }

    /// The names an account mentions, each once, in order.
    static func mentionedNames(in text: String) -> [String] {
        var seen = Set<String>()
        return segments(in: text).compactMap { segment in
            guard case .reference(let name) = segment, seen.insert(name).inserted else { return nil }
            return name
        }
    }

    static func event(named name: String, in world: World) -> TimelineEvent? {
        world.allEvents.first { $0.referenceName == name }
    }

    /// The link a mention opens in view mode.
    static func url(for event: TimelineEvent) -> URL? {
        URL(string: "\(urlScheme):\(event.id.uuidString)")
    }

    /// The event a mention link points to, if it is still in the world.
    static func event(linkedBy url: URL, in world: World?) -> TimelineEvent? {
        guard url.scheme == urlScheme, let world,
              let id = UUID(uuidString: String(url.absoluteString.dropFirst(urlScheme.count + 1)))
        else { return nil }
        return world.allEvents.first { $0.id == id }
    }

    // MARK: Writing accounts

    /// The mention being typed, if the cursor sits just after `!` and name characters.
    static func activeToken(in text: String, at cursor: String.Index) -> Token? {
        guard cursor >= text.startIndex, cursor <= text.endIndex else { return nil }
        var start = cursor
        while start > text.startIndex {
            let previous = text.index(before: start)
            let character = text[previous]
            if character == "!" {
                guard startsMention(at: previous, in: text) else { return nil }
                return Token(range: previous..<cursor, query: String(text[start..<cursor]).lowercased())
            }
            guard isNameCharacter(character) || character == "-" else { return nil }
            start = previous
        }
        return nil
    }

    /// Events whose names start with the query come first, then those whose names or titles contain it.
    static func matches(for query: String, in world: World, excluding event: TimelineEvent, limit: Int = 12) -> [TimelineEvent] {
        let candidates = world.allEvents.filter { $0 != event && !$0.referenceName.isEmpty }
        guard !query.isEmpty else { return Array(candidates.prefix(limit)) }
        let prefixed = candidates.filter { $0.referenceName.hasPrefix(query) }
        let containing = candidates.filter {
            !$0.referenceName.hasPrefix(query)
                && ($0.referenceName.contains(query) || $0.title.lowercased().contains(query))
        }
        return Array((prefixed + containing).prefix(limit))
    }

    /// Replaces the token with a finished mention and a following space. Returns the new text and
    /// where the cursor should go.
    static func complete(_ token: Token, with event: TimelineEvent, in text: String) -> (text: String, cursor: String.Index) {
        let followedBySpace = token.range.upperBound < text.endIndex && text[token.range.upperBound].isWhitespace
        let mention = "!\(event.referenceName)" + (followedBySpace ? "" : " ")
        let offset = text.utf16.distance(from: text.startIndex, to: token.range.lowerBound) + mention.utf16.count
        let newText = text.replacingCharacters(in: token.range, with: mention)
        return (newText, String.Index(utf16Offset: offset, in: newText))
    }

    /// Renames every mention of `old` to `new`, leaving longer names that merely start with `old` alone.
    static func rewrite(_ text: String, from old: String, to new: String) -> String {
        segments(in: text).map { segment in
            switch segment {
            case .text(let string): string
            case .reference(let name): "!\(name == old ? new : name)"
            }
        }
        .joined()
    }

    // MARK: Characters

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// A `!` starts a mention unless it follows a letter or number.
    private static func startsMention(at index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return !isNameCharacter(text[text.index(before: index)])
    }
}
