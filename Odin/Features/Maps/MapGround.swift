import CoreGraphics

/// What shows on a map besides land and sea, from the bottom up. All but the reeds lie under the
/// land, so land drawn over them hides them.
enum MapScenery: CaseIterable {
    /// Lines that follow a river's flow.
    case current
    case sand
    /// Broken water, in rapids and below falls.
    case foam
    /// The edge a waterfall drops from.
    case falls
    case reeds

    var isAboveLand: Bool { self == .reeds }
}

/// A map's land and scenery, worked out from its strokes.
struct MapGround {
    var land: CGPath = CGMutablePath()
    private(set) var scenery: [MapScenery: CGPath] = [:]

    mutating func add(_ path: CGPath, to layer: MapScenery) {
        guard !path.isEmpty else { return }
        guard let old = scenery[layer] else { return scenery[layer] = path }
        guard layer != .sand else { return scenery[layer] = old.union(path) }
        let both = CGMutablePath()
        both.addPath(old)
        both.addPath(path)
        scenery[layer] = both
    }

    /// Takes away the scenery under something drawn over it.
    mutating func coverScenery(with outline: CGPath) {
        for (layer, path) in scenery where path.boundingBoxOfPath.intersects(outline.boundingBoxOfPath) {
            scenery[layer] = layer == .sand ? path.subtracting(outline) : path.lineSubtracting(outline)
        }
    }
}
