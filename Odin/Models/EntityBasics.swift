import Foundation

/// One piece of basic information about an entity, such as a character's folk.
struct BasicField: Identifiable, Hashable {
    /// The key it's stored under in `Entity.detailsJSON`. Never change or reuse a key; add a new field instead.
    let key: String
    let label: String
    let prompt: String
    /// Names a location: picked from the world's locations or typed, and kept as a link to that
    /// location (see `Entity.setLocation`) rather than as text.
    var isLocation = false

    var id: String { key }
}

/// The few facts each kind of entity has, shown at a glance beside its description.
/// Everything else goes in the description, and dates (a founding, a birth) are important dates
/// on a timeline.
enum EntityBasics {
    static let title = "At a Glance"

    static func fields(for kind: EntityKind) -> [BasicField] {
        switch kind {
        case .character: [
            BasicField(key: "folk", label: "Folk", prompt: "Human, elf, dwarf…"),
            BasicField(key: "age", label: "Age", prompt: "Forty winters, ageless…"),
            BasicField(key: "homeland", label: "Home", prompt: "The Vale of Eld", isLocation: true),
        ]
        case .group: [
            BasicField(key: "type", label: "Kind", prompt: "Guild, fellowship, adventuring party…"),
            BasicField(key: "base", label: "Based in", prompt: "The Gilded Hart", isLocation: true),
        ]
        case .faction: [
            BasicField(key: "type", label: "Kind", prompt: "Kingdom, empire, coalition, street gang…"),
            BasicField(key: "seat", label: "Seat", prompt: "Ironhold", isLocation: true),
        ]
        case .location: [
            BasicField(key: "type", label: "Type", prompt: "What sort of place it is"),
        ]
        }
    }

    /// The field that says what sort of thing it is (folk, kind of group or faction, type of
    /// location): shown under the name and on cards.
    static func leadField(for kind: EntityKind) -> BasicField? {
        fields(for: kind).first
    }

    /// Fields of the first, detailed sketch, now retired, in their old order. Kept only so
    /// `Entity.foldRetiredDetails` can move anything written in them into the description.
    static let retiredFields: [(key: String, label: String)] = [
        ("pronouns", "Pronouns"), ("age", "Age"), ("born", "Born"), ("folk", "Folk"), ("homeland", "Homeland"),
        ("occupation", "Occupation"), ("status", "Status"), ("type", "Kind"), ("seat", "Seat or territory"),
        ("founded", "Founded"), ("base", "Meeting place"), ("leadership", "Rule"), ("size", "Number"),
        ("strength", "Size and strength"), ("emblem", "Emblem and colours"), ("motto", "Motto"),
        ("appearance", "Looks"), ("marks", "Distinguishing marks"), ("personality", "Personality"),
        ("virtues", "Virtues"), ("flaws", "Flaws"), ("mannerisms", "Voice and mannerisms"),
        ("background", "Background"), ("purpose", "Purpose"), ("history", "History"),
        ("beliefs", "Beliefs and ideology"), ("aims", "Aims"), ("goals", "Goals and desires"), ("fears", "Fears"),
        ("secrets", "Secrets"), ("customs", "Customs"), ("culture", "Culture"), ("reputation", "Reputation"),
        ("skills", "Skills and abilities"), ("possessions", "Possessions"), ("military", "Arms"),
        ("wealth", "Wealth and trade"),
    ]
}

extension Entity {
    /// Moves the retired epithet, and anything written in retired sketch fields, to the end of the
    /// description as "Label: value" paragraphs, so nothing written earlier is hidden. Does
    /// nothing once they're empty.
    func foldRetiredDetails() {
        let kept = Set(EntityBasics.fields(for: kind).map(\.key))
        var remaining = details
        var paragraphs: [String] = []
        if !epithet.trimmed.isEmpty { paragraphs.append("Known as: \(epithet.trimmed)") }
        for (key, label) in EntityBasics.retiredFields where !kept.contains(key) {
            guard let value = remaining.removeValue(forKey: key), !value.trimmed.isEmpty else { continue }
            paragraphs.append("\(label): \(value.trimmed)")
        }
        guard !paragraphs.isEmpty else { return }
        summary = ([summary.trimmed] + paragraphs).filter { !$0.isEmpty }.joined(separator: "\n\n")
        details = remaining
        epithet = ""
    }
}
