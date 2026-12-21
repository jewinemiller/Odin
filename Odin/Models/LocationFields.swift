import Foundation
import SwiftData

/// Basic fields that name a location (`BasicField.isLocation`) are kept as ties to that location,
/// so renaming the location renames the field, and the location can list who names it.
extension Entity {
    /// The tie filling `field` with a location, if any.
    func locationTie(for field: BasicField) -> Tie? {
        (outgoingTies ?? []).first { $0.fieldKey == field.key }
    }

    func location(for field: BasicField) -> Entity? {
        locationTie(for: field)?.target
    }

    /// What a basic field shows: the linked location's name for location fields, else the text.
    func value(of field: BasicField) -> String {
        guard field.isLocation else { return detail(field).trimmed }
        return location(for: field)?.displayName ?? detail(field).trimmed
    }

    /// Points `field` at the world's location called `name`, creating an empty one if there's
    /// none. An empty name clears the field (the location itself stays). Nothing changes when
    /// the field already names a location called `name`.
    func setLocation(named name: String, for field: BasicField, in context: ModelContext) {
        let name = name.trimmed
        guard !name.isEmpty else {
            if let tie = locationTie(for: field) { context.delete(tie) }
            setDetail("", for: field)
            return
        }
        if let current = location(for: field), current.name.trimmed.caseInsensitiveCompare(name) == .orderedSame { return }
        guard let world else { return }
        setLocation(world.location(named: name) ?? world.addLocation(named: name, in: context), for: field, in: context)
    }

    /// Points `field` at `location`.
    func setLocation(_ location: Entity, for field: BasicField, in context: ModelContext) {
        if let tie = locationTie(for: field) {
            tie.target = location
        } else {
            let tie = Tie()
            context.insert(tie)
            tie.source = self
            tie.target = location
            tie.fieldKey = field.key
            tie.isOneWay = true
        }
        setDetail("", for: field)
    }

    /// Links location fields still holding typed text (from before they were links) to locations,
    /// creating any that don't exist yet. Does nothing once linked.
    func linkLocationFields(in context: ModelContext) {
        for field in EntityBasics.fields(for: kind) where field.isLocation && !detail(field).trimmed.isEmpty {
            guard locationTie(for: field) == nil else {
                setDetail("", for: field)
                continue
            }
            setLocation(named: detail(field), for: field, in: context)
        }
    }

    /// For a location: the entities whose location fields name it, with each field's label.
    var namedHereBy: [(entity: Entity, label: String)] {
        (incomingTies ?? [])
            .filter { !$0.fieldKey.isEmpty }
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { tie in
                guard let source = tie.source else { return nil }
                let label = EntityBasics.fields(for: source.kind).first { $0.key == tie.fieldKey }?.label ?? ""
                return (source, label)
            }
    }
}

extension World {
    /// The location with this name, ignoring case.
    func location(named name: String) -> Entity? {
        entities(of: .location).first { $0.name.trimmed.caseInsensitiveCompare(name.trimmed) == .orderedSame }
    }

    /// Creates an empty location called `name`.
    func addLocation(named name: String, in context: ModelContext) -> Entity {
        let location = Entity(kind: .location, name: name.trimmed)
        context.insert(location)
        location.world = self
        location.referenceName = LocationReferences.uniqueName(for: location, in: self)
        return location
    }
}
