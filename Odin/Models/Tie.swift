import Foundation
import SwiftData

/// A link between two entities. Usually a relationship, one way and in the user's own words: on the
/// source's page, what the target is to it ("Father", "Sworn enemy"). It shows only on the
/// source's page. When `isNesting`, it says instead that the source is part of the target (a duchy
/// within a kingdom), which builds the faction outline. When `fieldKey` is set, it fills one of
/// the source's location fields (a character's Home) with the target location.
@Model
final class Tie {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var source: Entity?
    var target: Entity?
    /// The relationship, as written on the source's page: "Father", "Liege", "Sworn enemy".
    var label: String = ""
    /// True when the source is part of the target, rather than related to it.
    var isNesting: Bool = false
    /// The key of the source's location field this tie fills, such as "homeland"; empty for
    /// relationships and nesting.
    var fieldKey: String = ""
    /// True for relationships made one way. Older ones read both ways; `splitIntoOneWay` makes
    /// each into two.
    var isOneWay: Bool = false
    /// Legacy: what the source was to the target in two-way relationships. `splitIntoOneWay`
    /// moves it into a tie of its own.
    var reverseLabel: String = ""
    /// Legacy: the fixed kind of tie from the first version. `convertRetiredKind` turns it into
    /// labels or nesting.
    var kindRaw: String = ""
    /// Legacy: a detail of the tie. `convertRetiredKind` folds it into the labels.
    var note: String = ""

    init() {}
}

extension Entity {
    /// The relationships written on this entity's page, oldest first.
    var relationships: [Tie] {
        (outgoingTies ?? []).filter { !$0.isNesting && $0.fieldKey.isEmpty && $0.target != nil }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Writes on this entity's page what its relationship with `other` is.
    func relate(to other: Entity, as label: String, in context: ModelContext) {
        let tie = Tie()
        context.insert(tie)
        tie.source = self
        tie.target = other
        tie.label = label.trimmed
        tie.isOneWay = true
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
        container != self && Self.nestable.contains(kind) && Self.nestable.contains(container.kind)
            && nestingTie(within: container) == nil && !container.isWithin(self)
    }

    /// The kinds that can be part of one another.
    static let nestable: Set<EntityKind> = [.group, .faction]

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
    /// brackets. Does nothing once converted. Run before `splitIntoOneWay`.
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

    /// Splits a relationship from when they read both ways into two one-way ones, so each page
    /// keeps showing what it showed: the source's keeps `label`, the target's gets `reverseLabel`
    /// (or `label` when that was empty). Does nothing to nesting or once split.
    func splitIntoOneWay(in context: ModelContext) {
        guard !isNesting, fieldKey.isEmpty, !isOneWay else { return }
        isOneWay = true
        let reverse = reverseLabel.trimmed.isEmpty ? label : reverseLabel
        reverseLabel = ""
        guard let source, let target else { return }
        target.relate(to: source, as: reverse, in: context)
    }
}
