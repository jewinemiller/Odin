import Foundation
import SwiftData

/// A link between two entities. Usually a relationship in the user's own words: what each is to
/// the other ("Father" and "Daughter", or "Sworn enemy" both ways). When `isNesting`, it says
/// instead that the source is part of the target (a duchy within a kingdom), which builds the
/// faction outline.
@Model
final class Tie {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var source: Entity?
    var target: Entity?
    /// What the target is to the source: "Father", "Liege", "Sworn enemy".
    var label: String = ""
    /// What the source is to the target: "Daughter", "Vassal". Empty when it's the same as `label`.
    var reverseLabel: String = ""
    /// True when the source is part of the target, rather than related to it.
    var isNesting: Bool = false
    /// Legacy: the fixed kind of tie from the first version. `convertRetiredKind` turns it into
    /// labels or nesting.
    var kindRaw: String = ""
    /// Legacy: a detail of the tie. `convertRetiredKind` folds it into the labels.
    var note: String = ""

    init() {}

    /// The other end of the tie, seen from `entity`.
    func counterpart(of entity: Entity) -> Entity? {
        source == entity ? target : source
    }

    /// What the other end is to `entity`, as written: "Father" on the child's page.
    func label(seenFrom entity: Entity) -> String {
        if source == entity { return label }
        return reverseLabel.trimmed.isEmpty ? label : reverseLabel
    }

    /// Rewrites the relationship from `entity`'s side: `other` is `entity`'s `otherIs`, and
    /// `entity` is `other`'s `entityIs` (empty when it's the same).
    func describe(from entity: Entity, to other: Entity, otherIs: String, entityIs: String) {
        source = entity
        target = other
        label = otherIs.trimmed
        let reverse = entityIs.trimmed
        reverseLabel = reverse.caseInsensitiveCompare(label) == .orderedSame ? "" : reverse
    }
}

extension Entity {
    /// Relationships this entity is part of (not nesting), oldest first.
    var relationships: [Tie] {
        ties.filter { !$0.isNesting && $0.counterpart(of: self) != nil }
    }

    /// Relates this entity to `other` in the user's words.
    func relate(to other: Entity, otherIs: String, selfIs: String, in context: ModelContext) {
        let tie = Tie()
        context.insert(tie)
        tie.describe(from: self, to: other, otherIs: otherIs, entityIs: selfIs)
    }

    // MARK: Nesting

    /// Groups and factions this one is directly part of.
    var containers: [Entity] {
        (outgoingTies ?? []).filter(\.isNesting).compactMap(\.target)
    }

    /// Groups and factions directly part of this one.
    var parts: [Entity] {
        (incomingTies ?? []).filter(\.isNesting).compactMap(\.source)
    }

    /// The tie that puts this entity directly within `container`, if any.
    func nestingTie(within container: Entity) -> Tie? {
        (outgoingTies ?? []).first { $0.isNesting && $0.target == container }
    }

    /// Whether this entity is part of `other`, directly or by steps.
    func isWithin(_ other: Entity) -> Bool {
        var visited: Set<UUID> = []
        var frontier = containers
        while let current = frontier.popLast() {
            if current == other { return true }
            guard visited.insert(current.id).inserted else { continue }
            frontier.append(contentsOf: current.containers)
        }
        return false
    }

    /// Whether this entity can be placed within `container`: both are groups or factions, it isn't
    /// there already, and it wouldn't make a loop (a kingdom inside its own duchy).
    func canNest(within container: Entity) -> Bool {
        container != self && kind != .character && container.kind != .character
            && nestingTie(within: container) == nil && !container.isWithin(self)
    }

    func nest(within container: Entity, in context: ModelContext) {
        let tie = Tie()
        context.insert(tie)
        tie.isNesting = true
        tie.source = self
        tie.target = container
    }
}

// MARK: - Retired kinds

extension Tie {
    /// The first version's fixed kinds, as labels: (what the target is to the source, what the
    /// source is to the target, empty when the same). `partOf` became nesting instead.
    private static let retiredKinds: [String: (label: String, reverse: String)] = [
        "parentOf": ("Child", "Parent"), "siblingOf": ("Sibling", ""), "spouseOf": ("Spouse", ""),
        "kinOf": ("Kin", ""), "loverOf": ("Lover", ""), "friendOf": ("Friend", ""),
        "mentorOf": ("Student", "Mentor"), "rivalOf": ("Rival", ""), "memberOf": ("Member of", "Member"),
        "leaderOf": ("Leads", "Leader"), "serves": ("Serves", "Servant"), "alliedWith": ("Ally", ""),
        "enemyOf": ("Enemy", ""), "atWarWith": ("At war", ""), "atPeaceWith": ("At peace", ""),
        "tradesWith": ("Trading partner", ""), "vassalOf": ("Overlord", "Vassal"),
        "associatedWith": ("Associate", ""),
    ]

    /// Turns a tie made with a fixed kind into nesting, or into labels with any note added in
    /// brackets. Does nothing once converted.
    func convertRetiredKind() {
        guard !kindRaw.isEmpty else { return }
        defer {
            kindRaw = ""
            note = ""
        }
        if kindRaw == "partOf" {
            isNesting = true
            return
        }
        let names = Self.retiredKinds[kindRaw] ?? ("Associate", "")
        let detail = note.trimmed.isEmpty ? "" : " (\(note.trimmed))"
        label = names.label + detail
        reverseLabel = names.reverse.isEmpty ? "" : names.reverse + detail
    }
}
