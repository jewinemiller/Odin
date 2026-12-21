import Foundation
import SwiftData

/// A relationship between two entities: kin, lovers, enemies, membership, a faction being part of
/// another, an alliance, a war. Ties run from `source` to `target` ("source is parent of target");
/// symmetric kinds read the same from both ends.
@Model
final class Tie {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var source: Entity?
    var target: Entity?
    /// `TieKind` raw value.
    var kindRaw: String = TieKind.associatedWith.rawValue
    /// A detail of the tie: a role ("Captain"), a degree ("second cousin"), a time ("since the Long Winter").
    var note: String = ""

    init(kind: TieKind, note: String = "") {
        self.kindRaw = kind.rawValue
        self.note = note
    }

    var kind: TieKind {
        get { TieKind(rawValue: kindRaw) ?? .associatedWith }
        set { kindRaw = newValue.rawValue }
    }

    /// The other end of the tie, seen from `entity`.
    func counterpart(of entity: Entity) -> Entity? {
        source == entity ? target : source
    }

    /// How the tie reads from `entity`'s side.
    func role(seenFrom entity: Entity) -> TieRole {
        TieRole(kind: kind, isForward: kind.isSymmetric || source == entity)
    }
}

/// The families of tie, which order the relationship panels.
enum TieCategory: String, CaseIterable {
    case family = "Family"
    case bonds = "Bonds"
    case allegiance = "Allegiance"
    case diplomacy = "Diplomacy"
    case other = "Associations"
}

enum TieKind: String, CaseIterable {
    // Family
    case parentOf, siblingOf, spouseOf, kinOf
    // Bonds
    case loverOf, friendOf, mentorOf, rivalOf
    // Allegiance
    case memberOf, leaderOf, partOf, serves
    // Diplomacy
    case alliedWith, enemyOf, atWarWith, atPeaceWith, tradesWith, vassalOf
    // Other
    case associatedWith

    var category: TieCategory {
        switch self {
        case .parentOf, .siblingOf, .spouseOf, .kinOf: .family
        case .loverOf, .friendOf, .mentorOf, .rivalOf: .bonds
        case .memberOf, .leaderOf, .partOf, .serves: .allegiance
        case .alliedWith, .enemyOf, .atWarWith, .atPeaceWith, .tradesWith, .vassalOf: .diplomacy
        case .associatedWith: .other
        }
    }

    var isSymmetric: Bool {
        switch self {
        case .parentOf, .mentorOf, .memberOf, .leaderOf, .partOf, .serves, .vassalOf: false
        default: true
        }
    }

    /// How the tie reads from its source: "Parent of".
    var forwardPhrase: String {
        switch self {
        case .parentOf: "Parent of"
        case .siblingOf: "Sibling of"
        case .spouseOf: "Spouse of"
        case .kinOf: "Kin of"
        case .loverOf: "Lover of"
        case .friendOf: "Friend of"
        case .mentorOf: "Mentor of"
        case .rivalOf: "Rival of"
        case .memberOf: "Member of"
        case .leaderOf: "Leads"
        case .partOf: "Part of"
        case .serves: "Serves"
        case .alliedWith: "Allied with"
        case .enemyOf: "Enemy of"
        case .atWarWith: "At war with"
        case .atPeaceWith: "At peace with"
        case .tradesWith: "Trades with"
        case .vassalOf: "Vassal of"
        case .associatedWith: "Associated with"
        }
    }

    /// How the tie reads from its target: "Child of".
    var reversePhrase: String {
        switch self {
        case .parentOf: "Child of"
        case .mentorOf: "Student of"
        case .memberOf: "Has as member"
        case .leaderOf: "Led by"
        case .partOf: "Includes"
        case .serves: "Served by"
        case .vassalOf: "Overlord of"
        default: forwardPhrase
        }
    }

    /// Which kinds of entity may stand at the source and at the target.
    private var allowedEnds: (source: Set<EntityKind>, target: Set<EntityKind>) {
        let anyone = Set(EntityKind.allCases)
        let people: Set<EntityKind> = [.character]
        let bodies: Set<EntityKind> = [.group, .faction]
        switch self {
        case .parentOf, .siblingOf, .spouseOf, .kinOf, .loverOf, .friendOf, .mentorOf:
            return (people, people)
        case .memberOf:
            return ([.character, .group], bodies)
        case .leaderOf:
            return (anyone, bodies)
        case .partOf:
            return (bodies, bodies)
        case .serves:
            return ([.character, .group], anyone)
        case .vassalOf:
            return ([.character, .faction], [.character, .faction])
        case .rivalOf, .alliedWith, .enemyOf, .associatedWith:
            return (anyone, anyone)
        case .atWarWith, .atPeaceWith, .tradesWith:
            return ([.group, .faction, .character], [.group, .faction])
        }
    }

    func allows(source: EntityKind, target: EntityKind) -> Bool {
        let ends = allowedEnds
        if ends.source.contains(source) && ends.target.contains(target) { return true }
        return isSymmetric && ends.source.contains(target) && ends.target.contains(source)
    }

    /// For ties that rank one end above the other, which end is higher. Such ties may not loop
    /// (a kingdom can't be part of its own duchy, nor anyone their own ancestor).
    var higherEnd: KeyPath<Tie, Entity?>? {
        switch self {
        case .parentOf, .mentorOf: \.source
        case .partOf, .vassalOf, .memberOf, .serves: \.target
        default: nil
        }
    }
}

/// A tie kind as seen from one end: the phrase that end reads, and which end it is.
struct TieRole: Hashable, Identifiable {
    let kind: TieKind
    /// True when the entity viewing it is the tie's source (always true for symmetric kinds).
    let isForward: Bool

    var id: String { "\(kind.rawValue)-\(isForward)" }

    var phrase: String { isForward ? kind.forwardPhrase : kind.reversePhrase }

    /// Every way `entity` could be tied to `other`, in panel order.
    static func options(from entity: EntityKind, to other: EntityKind) -> [TieRole] {
        TieKind.allCases.flatMap { kind -> [TieRole] in
            if kind.isSymmetric {
                return kind.allows(source: entity, target: other) ? [TieRole(kind: kind, isForward: true)] : []
            }
            var roles: [TieRole] = []
            if kind.allows(source: entity, target: other) { roles.append(TieRole(kind: kind, isForward: true)) }
            if kind.allows(source: other, target: entity) { roles.append(TieRole(kind: kind, isForward: false)) }
            return roles
        }
    }
}

extension Entity {
    /// Whether tying this entity to `other` in `role` is allowed: not to itself, not twice, and not
    /// in a loop of a ranked tie.
    func canTie(to other: Entity, as role: TieRole, replacing existing: Tie? = nil) -> Bool {
        guard other != self else { return false }
        let duplicate = ties.contains { tie in
            tie != existing && tie.counterpart(of: self) == other && tie.role(seenFrom: self) == role
        }
        guard !duplicate else { return false }
        guard role.kind.higherEnd != nil else { return true }
        let (higher, lower) = ends(of: role, with: other).higherAndLower
        return !lower.isAbove(higher, through: role.kind, ignoring: existing)
    }

    /// Ties this entity to `other` in `role`. The tie must be inserted into the context first.
    func attach(_ tie: Tie, to other: Entity, as role: TieRole) {
        tie.kind = role.kind
        let ends = ends(of: role, with: other)
        tie.source = ends.source
        tie.target = ends.target
    }

    private func ends(of role: TieRole, with other: Entity) -> TieEnds {
        role.isForward ? TieEnds(kind: role.kind, source: self, target: other) : TieEnds(kind: role.kind, source: other, target: self)
    }

    /// Whether this entity ranks above `entity` through ties of `kind`, directly or by steps.
    fileprivate func isAbove(_ entity: Entity, through kind: TieKind, ignoring skipped: Tie?) -> Bool {
        var visited: Set<UUID> = []
        var frontier = [entity]
        while let current = frontier.popLast() {
            guard visited.insert(current.id).inserted else { continue }
            for tie in current.ties where tie.kind == kind && tie != skipped {
                guard let higher = kind.higherEnd.flatMap({ tie[keyPath: $0] }), higher != current else { continue }
                if higher == self { return true }
                frontier.append(higher)
            }
        }
        return false
    }
}

private struct TieEnds {
    let kind: TieKind
    let source: Entity
    let target: Entity

    var higherAndLower: (higher: Entity, lower: Entity) {
        kind.higherEnd == \Tie.source ? (source, target) : (target, source)
    }
}
