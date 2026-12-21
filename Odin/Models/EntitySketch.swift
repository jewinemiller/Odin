import Foundation

/// One detail of a sketch, such as a character's appearance.
struct SketchField: Identifiable, Hashable {
    /// The key it's stored under. Never change a key once released; add a new field instead.
    let key: String
    let label: String
    let prompt: String
    /// Facts are short and shown at a glance; prose fields are paragraphs in the article.
    var isFact = false

    var id: String { key }
}

/// A titled group of sketch fields, shown as one article section (or the At a Glance box for facts).
struct SketchSection: Identifiable {
    let title: String
    let fields: [SketchField]

    var id: String { title }
}

/// The detailed sketch each kind of entity starts with: its at-a-glance facts, then the article.
enum EntitySketch {
    /// The facts section's title.
    static let factsTitle = "At a Glance"

    static func sections(for kind: EntityKind) -> [SketchSection] {
        switch kind {
        case .character: character
        case .group: group
        case .faction: faction
        }
    }

    /// The field that says what sort of group or faction it is.
    static func typeField(for kind: EntityKind) -> SketchField? {
        sections(for: kind).first?.fields.first { $0.key == "type" }
    }

    // MARK: Character

    private static let character: [SketchSection] = [
        SketchSection(title: factsTitle, fields: [
            fact("pronouns", "Pronouns", "she/her, he/him, they/them"),
            fact("age", "Age", "Forty winters, ageless…"),
            fact("born", "Born", "1012 CE, in Haldor's Reach"),
            fact("folk", "Folk", "Human, elven, half-giant…"),
            fact("homeland", "Homeland", "The Vale of Eld"),
            fact("occupation", "Occupation", "Ranger, exiled heir"),
            fact("status", "Status", "Living, missing, slain…"),
        ]),
        SketchSection(title: "Appearance", fields: [
            prose("appearance", "Looks", "Height, build, colouring, dress, how they carry themselves"),
            prose("marks", "Distinguishing marks", "Scars, tattoos, a limp, an unforgettable voice"),
        ]),
        SketchSection(title: "Temperament", fields: [
            prose("personality", "Personality", "How they think, feel and treat others"),
            prose("virtues", "Virtues", "What is best in them"),
            prose("flaws", "Flaws", "What undoes them"),
            prose("mannerisms", "Voice and mannerisms", "How they speak, habits, tells"),
        ]),
        SketchSection(title: "History", fields: [
            prose("background", "Background", "Where they come from and what shaped them"),
        ]),
        SketchSection(title: "Drives", fields: [
            prose("goals", "Goals and desires", "What they want, and why"),
            prose("fears", "Fears", "What they dread"),
            prose("secrets", "Secrets", "What they hide, and from whom"),
        ]),
        SketchSection(title: "Gifts", fields: [
            prose("skills", "Skills and abilities", "Training, talents, magic"),
            prose("possessions", "Possessions", "Arms, heirlooms, treasures"),
        ]),
    ]

    // MARK: Group

    private static let group: [SketchSection] = [
        SketchSection(title: factsTitle, fields: [
            fact("type", "Kind of group", "Adventuring party, guild, order…"),
            fact("founded", "Founded", "In the spring of 1066 CE"),
            fact("base", "Meeting place", "The Gilded Hart, Haldor's Reach"),
            fact("size", "Number", "Nine companions"),
            fact("emblem", "Emblem and colours", "A white hart on green"),
            fact("motto", "Motto", "Together, or not at all"),
        ]),
        SketchSection(title: "Purpose", fields: [
            prose("purpose", "Aims", "Why they came together and what they seek"),
        ]),
        SketchSection(title: "History", fields: [
            prose("history", "History", "How the group formed and what it has done"),
        ]),
        SketchSection(title: "Ways", fields: [
            prose("customs", "Customs and rules", "Oaths, rites, how members join and leave"),
            prose("reputation", "Reputation", "How others see them"),
        ]),
    ]

    // MARK: Faction

    private static let faction: [SketchSection] = [
        SketchSection(title: factsTitle, fields: [
            fact("type", "Kind of faction", "Kingdom, empire, coalition, street gang…"),
            fact("seat", "Seat or territory", "Ironhold, and the lands of the March"),
            fact("founded", "Founded", "412 CE"),
            fact("leadership", "Rule", "Hereditary monarchy under Queen Ysolde"),
            fact("strength", "Size and strength", "Forty thousand souls, three legions"),
            fact("emblem", "Emblem and colours", "A black crown on gold"),
            fact("motto", "Motto", "Iron endures"),
        ]),
        SketchSection(title: "History", fields: [
            prose("history", "History", "How it rose, and what it has weathered"),
        ]),
        SketchSection(title: "Beliefs", fields: [
            prose("beliefs", "Beliefs and ideology", "Faith, law, what it holds to be right"),
            prose("aims", "Aims", "What it wants, and from whom"),
        ]),
        SketchSection(title: "Culture", fields: [
            prose("culture", "Customs and culture", "Daily life, festivals, dress, language"),
        ]),
        SketchSection(title: "Power", fields: [
            prose("military", "Arms", "Armies, fleets, champions, enforcers"),
            prose("wealth", "Wealth and trade", "What it makes, sells and covets"),
        ]),
    ]

    private static func fact(_ key: String, _ label: String, _ prompt: String) -> SketchField {
        SketchField(key: key, label: label, prompt: prompt, isFact: true)
    }

    private static func prose(_ key: String, _ label: String, _ prompt: String) -> SketchField {
        SketchField(key: key, label: label, prompt: prompt)
    }
}
