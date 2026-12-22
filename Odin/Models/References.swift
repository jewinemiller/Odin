import Foundation

/// What a mention in free text points to, by the sign it starts with.
enum MentionKind: CaseIterable, Hashable {
    /// `!name`: an event.
    case event
    /// `#name`: a location.
    case location
    /// `@name`: a character, group or faction. Naming someone new creates a character (see
    /// `EntityReferences.createMentionedCharacters`).
    case person

    var sigil: Character {
        switch self {
        case .event: "!"
        case .location: "#"
        case .person: "@"
        }
    }

    /// The kinds of entity this sign mentions; empty for events.
    var entityKinds: [EntityKind] {
        switch self {
        case .event: []
        case .location: [.location]
        case .person: EntityKind.peoples
        }
    }

    init?(sigil: Character) {
        guard let kind = Self.allCases.first(where: { $0.sigil == sigil }) else { return nil }
        self = kind
    }
}

/// Where a mention leads.
enum MentionTarget: Hashable {
    case event(TimelineEvent)
    /// A location, character, group or faction.
    case entity(Entity)
}

/// Mentions in free text (event accounts and descriptions): `!reference-name` for an event,
/// `#reference-name` for a location and `@reference-name` for a character, group or faction in the
/// same world. A reference name is the title in lowercase, words joined by dashes, punctuation
/// dropped, with `-2`, `-3`, … added to later ones of the same sign that share it. Names are
/// stored on the event or entity, so deleting one never renumbers another. Naming and lookup for each kind live in `EventReferences` and `EntityReferences`.
enum References {
    /// A run of text: plain, or a mention.
    enum Segment {
        case text(String)
        case mention(MentionKind, String)
    }

    /// The mention being typed just before the cursor, which suggestions will replace.
    struct Token: Equatable {
        let kind: MentionKind
        let range: Range<String.Index>
        /// What has been typed after the sign so far; may be empty.
        let query: String
    }

    // MARK: Names

    /// "The Battle of Ford-Crossing" → "the-battle-of-ford-crossing". Punctuation is dropped.
    static func slug(for title: String) -> String {
        title.lowercased()
            .split { $0.isWhitespace || $0 == "-" }
            .map { $0.filter(isNameCharacter) }
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    /// The name for `title`, numbered if `taken` already holds it.
    static func uniqueName(for title: String, taken: Set<String>) -> String {
        let base = slug(for: title)
        guard !base.isEmpty, taken.contains(base) else { return base }
        var index = 2
        while taken.contains("\(base)-\(index)") { index += 1 }
        return "\(base)-\(index)"
    }

    /// Whether `name` is `base` itself or `base` with a duplicate number, so a retitled event or
    /// location that still gives the same name keeps its current one, number included.
    static func isName(_ name: String, derivedFrom base: String) -> Bool {
        guard !base.isEmpty else { return name.isEmpty }
        if name == base { return true }
        guard name.hasPrefix(base + "-") else { return false }
        let suffix = name.dropFirst(base.count + 1)
        return !suffix.isEmpty && suffix.allSatisfy(\.isNumber)
    }

    /// Candidates whose names start with the query first, then those whose names or titles contain it.
    static func ranked<T>(_ candidates: [T], for query: String, name: (T) -> String, title: (T) -> String, limit: Int) -> [T] {
        guard !query.isEmpty else { return Array(candidates.prefix(limit)) }
        let prefixed = candidates.filter { name($0).hasPrefix(query) }
        let containing = candidates.filter {
            !name($0).hasPrefix(query) && (name($0).contains(query) || title($0).lowercased().contains(query))
        }
        return Array((prefixed + containing).prefix(limit))
    }

    // MARK: Reading

    /// Splits text into plain runs and mentions. A sign straight after a letter or number
    /// ("Hail!", "C#", "ink@vale") is punctuation, not a mention.
    static func segments(in text: String) -> [Segment] {
        var segments: [Segment] = []
        var cursor = text.startIndex
        for mention in mentions(in: text) {
            if cursor < mention.range.lowerBound {
                segments.append(.text(String(text[cursor..<mention.range.lowerBound])))
            }
            segments.append(.mention(mention.kind, mention.typed.lowercased()))
            cursor = mention.range.upperBound
        }
        if cursor < text.endIndex { segments.append(.text(String(text[cursor...]))) }
        return segments
    }

    /// The mentions of one kind in the text as typed (capitals kept), each once, in order.
    static func typedMentions(_ kind: MentionKind, in text: String) -> [String] {
        var seen = Set<String>()
        return mentions(in: text).compactMap { mention in
            guard mention.kind == kind, seen.insert(mention.typed.lowercased()).inserted else { return nil }
            return mention.typed
        }
    }

    /// Every mention in the text: its kind, the name as typed, and where it sits.
    private static func mentions(in text: String) -> [(kind: MentionKind, typed: String, range: Range<String.Index>)] {
        text.matches(of: /([!#@])([\p{L}\p{N}]+(?:-[\p{L}\p{N}]+)*)/).compactMap { match in
            guard startsMention(at: match.range.lowerBound, in: text),
                  let kind = MentionKind(sigil: match.output.1.first ?? " ")
            else { return nil }
            return (kind, String(match.output.2), match.range)
        }
    }

    /// The names of one kind the text mentions, each once, in order.
    static func mentionedNames(_ kind: MentionKind, in text: String) -> [String] {
        var seen = Set<String>()
        return segments(in: text).compactMap { segment in
            guard case .mention(kind, let name) = segment, seen.insert(name).inserted else { return nil }
            return name
        }
    }

    /// What a mention points to, if it's still in the world.
    static func target(of kind: MentionKind, named name: String, in world: World?) -> MentionTarget? {
        guard let world else { return nil }
        guard kind != .event else {
            return EventReferences.event(named: name, in: world).map(MentionTarget.event)
        }
        return EntityReferences.entity(named: name, kind: kind, in: world).map(MentionTarget.entity)
    }

    /// The text with each mention replaced by its event's or location's name, for previews.
    /// Unknown names stay as typed.
    static func plainText(_ text: String, in world: World?) -> String {
        segments(in: text).map { segment in
            switch segment {
            case .text(let string): string
            case .mention(let kind, let name): target(of: kind, named: name, in: world)?.title ?? "\(kind.sigil)\(name)"
            }
        }
        .joined()
    }

    private static let eventScheme = "odin-event"
    private static let entityScheme = "odin-entity"

    /// The link a mention opens in view mode.
    static func url(for target: MentionTarget) -> URL? {
        switch target {
        case .event(let event): URL(string: "\(eventScheme):\(event.id.uuidString)")
        case .entity(let entity): URL(string: "\(entityScheme):\(entity.id.uuidString)")
        }
    }

    /// What a mention link points to, if it's still in the world.
    static func target(linkedBy url: URL, in world: World?) -> MentionTarget? {
        guard let world, let scheme = url.scheme,
              let id = UUID(uuidString: String(url.absoluteString.dropFirst(scheme.count + 1)))
        else { return nil }
        switch scheme {
        case eventScheme: return world.allEvents.first { $0.id == id }.map(MentionTarget.event)
        case entityScheme: return (world.entities ?? []).first { $0.id == id }.map(MentionTarget.entity)
        default: return nil
        }
    }

    // MARK: Writing

    /// The mention being typed, if the cursor sits just after a sign and name characters.
    static func activeToken(in text: String, at cursor: String.Index) -> Token? {
        guard cursor >= text.startIndex, cursor <= text.endIndex else { return nil }
        var start = cursor
        while start > text.startIndex {
            let previous = text.index(before: start)
            let character = text[previous]
            if let kind = MentionKind(sigil: character) {
                guard startsMention(at: previous, in: text) else { return nil }
                return Token(kind: kind, range: previous..<cursor, query: String(text[start..<cursor]).lowercased())
            }
            guard isNameCharacter(character) || character == "-" else { return nil }
            start = previous
        }
        return nil
    }

    /// Replaces the token with a finished mention of `name` and a following space. Returns the new
    /// text and where the cursor should go.
    static func complete(_ token: Token, with name: String, in text: String) -> (text: String, cursor: String.Index) {
        let followedBySpace = token.range.upperBound < text.endIndex && text[token.range.upperBound].isWhitespace
        let mention = "\(token.kind.sigil)\(name)" + (followedBySpace ? "" : " ")
        let offset = text.utf16.distance(from: text.startIndex, to: token.range.lowerBound) + mention.utf16.count
        let newText = text.replacingCharacters(in: token.range, with: mention)
        return (newText, String.Index(utf16Offset: offset, in: newText))
    }

    /// Renames every mention of `old` (of one kind) to `new`, leaving longer names that merely
    /// start with `old` alone.
    static func rewrite(_ text: String, _ kind: MentionKind, from old: String, to new: String) -> String {
        segments(in: text).map { segment in
            switch segment {
            case .text(let string): string
            case .mention(let mentionKind, let name): "\(mentionKind.sigil)\(mentionKind == kind && name == old ? new : name)"
            }
        }
        .joined()
    }

    // MARK: Characters

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// A sign starts a mention unless it follows a letter or number.
    private static func startsMention(at index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        return !isNameCharacter(text[text.index(before: index)])
    }
}

extension MentionTarget {
    /// The name a mention shows in place of its reference name.
    var title: String {
        switch self {
        case .event(let event): event.headline
        case .entity(let entity): entity.displayName
        }
    }
}

extension World {
    /// Renames every mention of `old` to `new` in the world's accounts and descriptions.
    func rewriteMentions(_ kind: MentionKind, from old: String, to new: String) {
        let mention = "\(kind.sigil)\(old)"
        for event in allEvents where event.summary.contains(mention) {
            event.summary = References.rewrite(event.summary, kind, from: old, to: new)
        }
        for entity in entities ?? [] where entity.summary.contains(mention) {
            entity.summary = References.rewrite(entity.summary, kind, from: old, to: new)
        }
    }
}

/// The names a text mentions, by kind, taken when editing begins, so that ending the edit can tell
/// which mentions are new.
struct MentionSnapshot {
    private let names: [MentionKind: Set<String>]

    init(of text: String) {
        names = Dictionary(uniqueKeysWithValues: MentionKind.allCases.map { ($0, Set(References.mentionedNames($0, in: text))) })
    }

    func names(_ kind: MentionKind) -> Set<String> {
        names[kind] ?? []
    }
}
