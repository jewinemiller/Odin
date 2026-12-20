import SwiftUI

/// Sample world used by the design mockups: the land of Eldmere.
enum MockData {
    struct Era: Identifiable {
        let id: String
        let name: String
        let span: String
        let weight: CGFloat  // relative width on the era ribbon
    }

    struct Event: Identifiable {
        var id: String { title }
        let title: String
        let eraID: String
        let year: String
        let place: String
        let people: [String]
        let summary: String
        var isTurningPoint = false
    }

    struct Relation: Identifiable {
        var id: String { name }
        let name: String
        let role: String
    }

    // MARK: Chronicle

    static let eras = [
        Era(id: "roots", name: "Age of Roots", span: "R.A. 1–902", weight: 1),
        Era(id: "ash", name: "Age of Ash", span: "A.A. 1–415", weight: 1.4),
        Era(id: "crowns", name: "Age of Crowns", span: "C.A. 1–", weight: 0.7),
    ]

    static let events = [
        Event(title: "The First Seeding", eraID: "roots", year: "R.A. 1", place: "The Heartwood",
              people: ["The Nine Wardens"],
              summary: "The great ash is planted at the heart of the world, and the Nine Wardens swear to tend it.",
              isTurningPoint: true),
        Event(title: "The Oath of the Wardens", eraID: "roots", year: "R.A. 88", place: "Thornhollow",
              people: ["Aldric the Grey"],
              summary: "The Wardens bind themselves to the Vale and take the grey cloak."),
        Event(title: "Founding of Haldor's Reach", eraID: "ash", year: "A.A. 203", place: "Haldor's Reach",
              people: ["Haldor Emberhand"],
              summary: "Haldor raises a watchfort on the black spur where the Lethe meets the sea."),
        Event(title: "The Long Winter", eraID: "ash", year: "A.A. 377–381", place: "The Ember March",
              people: ["Corwin Thornhollow"],
              summary: "Four years without a summer. The March starves and its garrisons thin."),
        Event(title: "The Breaking of the Ember Gate", eraID: "ash", year: "A.A. 412", place: "Haldor's Reach",
              people: ["Maerwyn Thornhollow", "Ysolde of the Vale", "The Ashen Host"],
              summary: "The Ashen Host breaks the Ember Gate with fire and ram. The defenders hold the inner stair until dawn, when riders from the Vale arrive and the Host withdraws.",
              isTurningPoint: true),
        Event(title: "Coronation of Queen Ysolde", eraID: "crowns", year: "C.A. 1", place: "Haldor's Reach",
              people: ["Ysolde of the Vale"],
              summary: "The Vale and the March are joined under one crown."),
    ]

    static let featuredEvent = events[4]

    static func events(in era: Era) -> [Event] {
        events.filter { $0.eraID == era.id }
    }

    // MARK: Character

    static let character = (
        name: "Maerwyn Thornhollow",
        epithet: "The Lantern of Haldor",
        tags: ["Human", "Warden", "Living"],
        facts: [
            InfoRow(label: "Born", value: "A.A. 371, Thornhollow"),
            InfoRow(label: "Kin", value: "Corwin Thornhollow, father"),
            InfoRow(label: "Allegiance", value: "The Wardens of the Vale"),
            InfoRow(label: "Titles", value: "Lantern of Haldor, Warden-Captain"),
            InfoRow(label: "Dwells", value: "Haldor's Reach"),
        ],
        appearance: "Tall and spare, with ash-blond hair cropped short after the Long Winter. A burn scar runs from her left wrist to the elbow, a keepsake of the Ember Gate. She wears the grey cloak of the Wardens, clasped with her father's iron brooch.",
        temperament: "Patient to the point of stubbornness and slow to anger. She trusts deeds over oaths and keeps her own counsel until she is certain. Those who serve under her say she remembers every name.",
        history: [
            "Born in the last quiet years before the Long Winter, Maerwyn was raised among the Wardens at Thornhollow. She lost her mother to the cold of A.A. 379 and came to Haldor's Reach with her father the following spring.",
            "When the Ashen Host broke the Ember Gate in A.A. 412, it was Maerwyn who held the inner stair until dawn and kept the beacon lit. The city has called her the Lantern ever since.",
        ],
        relations: [
            Relation(name: "Corwin Thornhollow", role: "Father"),
            Relation(name: "Ysolde of the Vale", role: "Sworn liege"),
            Relation(name: "Aldric the Grey", role: "Mentor, long dead"),
        ]
    )

    // MARK: Location

    static let location = (
        name: "Haldor's Reach",
        epithet: "Fortress city of the Ember March",
        tags: ["Fortress city", "Coastal", "Capital"],
        facts: [
            InfoRow(label: "Type", value: "Fortress city"),
            InfoRow(label: "Region", value: "The Ember March"),
            InfoRow(label: "Ruler", value: "Queen Ysolde"),
            InfoRow(label: "Population", value: "About 12,000"),
            InfoRow(label: "Founded", value: "A.A. 203, by Haldor Emberhand"),
        ],
        geography: "Haldor's Reach stands on a spur of black rock where the river Lethe meets the Pale Sea. Its walls climb the spur in three rings, and the Ember Gate guards the only road up from the plains.",
        history: "Founded as a watchfort against the eastern wastes, the Reach grew into the chief city of the March. It has fallen only once, and only for a night, when the Ember Gate was broken in A.A. 412.",
        culture: "Reachfolk light beacon-fires on every tower each midwinter in memory of the siege. Smithing is the city's pride, and Reach steel is traded as far as the Vale.",
        residents: ["Maerwyn Thornhollow", "Ysolde of the Vale", "Corwin Thornhollow"]
    )

    // MARK: Event

    static let eventDetail = (
        when: "A.A. 412 · Late Autumn",
        facts: [
            InfoRow(label: "Date", value: "A.A. 412, late autumn"),
            InfoRow(label: "Place", value: "Haldor's Reach"),
            InfoRow(label: "Duration", value: "One night"),
            InfoRow(label: "Outcome", value: "The Gate falls; the city holds"),
        ],
        summary: [
            "On the longest night of autumn, the Ashen Host broke the Ember Gate of Haldor's Reach with fire and ram. The outer ring fell before midnight.",
            "The defenders held the inner stair until dawn, when riders from the Vale arrived and the Host withdrew into the wastes.",
        ],
        causes: [
            "The Long Winter left the March's garrisons thin and hungry.",
            "The Ashen Host united the eastern clans under one banner.",
            "The Gate's old wards had not been renewed since the Age of Roots.",
        ],
        consequences: [
            "Maerwyn Thornhollow is named the Lantern of Haldor.",
            "The Vale and the March are bound by treaty.",
            "Ysolde of the Vale is crowned three years later, beginning the Age of Crowns.",
        ],
        participants: [
            Relation(name: "Maerwyn Thornhollow", role: "Held the inner stair"),
            Relation(name: "Ysolde of the Vale", role: "Led the relief riders"),
            Relation(name: "The Ashen Host", role: "Besiegers"),
        ]
    )
}
