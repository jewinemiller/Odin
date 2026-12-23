import Foundation
import SwiftData

/// A hand-drawn map, of the whole world or of one of its locations.
@Model
final class WorldMap {
    var id: UUID = UUID()
    /// The land, as `LandStroke`s; nil until some is drawn. Read it with `land(from:)` and change it
    /// with `setLand`. Stored as a file beside the store (and an asset in iCloud), since it grows large.
    @Attribute(.externalStorage) var landData: Data?
    /// The ripple lines off its coasts; read and set them together through `ripples`.
    var rippleCount: Int = 0
    var rippleSpread: Double = 1
    var rippleGap: Double = 0
    /// Pen strokes from the first version of maps, as `PKDrawing` data. Still shown, never added to.
    @Attribute(.externalStorage) var drawingData: Data?
    var createdAt: Date = Date()
    /// When the land last changed; thumbnails redraw when it does.
    var updatedAt: Date = Date()

    var world: World?
    /// The location it shows; nil for the whole world.
    var location: Entity?

    init() {}

    /// What the map is of: "Riverhold", or the world's name.
    var title: String {
        location?.displayName ?? world?.name ?? "Map"
    }

    /// "City" for a location, or "Whole world".
    var subtitle: String {
        location?.descriptor ?? "Whole world"
    }
}

extension World {
    /// Maps of the whole world first, then those of its locations; oldest first in each.
    var sortedMaps: [WorldMap] {
        let sorted = (maps ?? []).sorted { $0.createdAt < $1.createdAt }
        return sorted.filter { $0.location == nil } + sorted.filter { $0.location != nil }
    }

    /// A new blank map of `location`, or of the whole world when nil.
    func addMap(of location: Entity?, context: ModelContext) -> WorldMap {
        let map = WorldMap()
        context.insert(map)
        map.world = self
        map.location = location
        return map
    }
}

extension Entity {
    /// Maps of this location, oldest first.
    var sortedMaps: [WorldMap] {
        (maps ?? []).sorted { $0.createdAt < $1.createdAt }
    }
}
