import CoreGraphics
import Foundation

/// Everything that can be set for a river, a branch or a segment: its width and the roughness of its
/// banks, and its course.
struct RiverSettings: Codable, Equatable {
    var brush = LandBrush(width: 7, roughness: 0.4)
    var style = RiverStyle()

    private static let key = "riverSettings"

    /// Those last used for a new river, kept from one map to the next.
    static var saved: RiverSettings {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return RiverSettings() }
            return (try? JSONDecoder().decode(RiverSettings.self, from: data)) ?? RiverSettings()
        }
        set {
            var kept = newValue
            // Which way it flows and its segments are one river's own.
            kept.style.isReversed = false
            kept.style.clearSegments()
            UserDefaults.standard.set(try? JSONEncoder().encode(kept), forKey: key)
        }
    }
}

/// Something placed on a river with one touch.
enum RiverAddition {
    case branch
    case island
}

/// A river being set, new or picked up from the map: its channels after each change made to it, and
/// which channel, segment, point and island the controls are for. It joins the map's land as one stroke when
/// it's finished.
struct RiverDraft {
    private struct Step {
        var channels: [RiverChannel]
        /// Whether the change was to a setting.
        var isSetting = false
    }

    /// Whether it's a new river, not one of the map's being changed.
    let isNew: Bool
    private var steps: [Step] = []
    private var undone: [Step] = []
    /// The river as it is now.
    private(set) var network = RiverNetwork([])
    /// Which channel's points show and can be moved: 0 for the river itself.
    private(set) var channel = 0
    /// The segment of that channel the controls are for; nil for all of it.
    private(set) var segment: Int?
    /// Which of the channel's points was last set, moved or tapped.
    private(set) var point: Int?
    /// Which of the channel's islands is selected, in place of any point.
    private(set) var island: Int?
    /// What the next touch places, if anything.
    private(set) var adding: RiverAddition?
    /// How a new river will be drawn, before it has any points.
    private var newRiver = RiverSettings.saved
    /// When a setting last changed, to tell one drag of a slider from the next.
    private var settingsChanged = Date.distantPast

    init() { isNew = true }

    init(changing stroke: LandStroke) {
        isNew = false
        network = RiverNetwork(stroke.channels)
        steps = [Step(channels: network.channels)]
    }

    var stroke: LandStroke? {
        guard let river = network.channels.first, isRiver else { return nil }
        return LandStroke(river: river, branches: Array(network.channels.dropFirst()))
    }

    var isEmpty: Bool { steps.isEmpty }
    /// Whether it has enough points to be a river.
    var isRiver: Bool { (network.channels.first?.points.count ?? 0) > 1 }
    var isBranch: Bool { channel > 0 }
    var points: [CGPoint] { current?.points ?? [] }

    private var current: RiverChannel? {
        network.channels.indices.contains(channel) ? network.channels[channel] : nil
    }

    // MARK: Steps

    var canUndo: Bool { steps.count > (isNew ? 0 : 1) }
    var hasUndone: Bool { !undone.isEmpty }

    mutating func undo() {
        guard canUndo, let step = steps.popLast() else { return }
        undone.append(step)
        if steps.isEmpty, let river = step.channels.first { newRiver = RiverSettings(brush: river.brush, style: river.style) }
        showLatestStep()
    }

    mutating func redo() {
        guard let step = undone.popLast() else { return }
        steps.append(step)
        showLatestStep()
    }

    private mutating func showLatestStep() {
        network = RiverNetwork(steps.last?.channels ?? [])
        if channel >= network.channels.count { channel = 0 }
        select(segment: segment)
        point = nil
        island = nil
        adding = nil
    }

    private mutating func add(_ changed: RiverNetwork) {
        network = changed
        steps.append(Step(channels: changed.channels))
        undone = []
    }

    // MARK: Choosing

    /// Sets the controls for one segment of the channel, or with nil for all of it.
    mutating func select(segment index: Int?) {
        segment = index.flatMap { $0 < points.count - 1 ? $0 : nil }
        settingsChanged = .distantPast
        guard segment != nil else { return }
        point = nil
        island = nil
    }

    /// Starts on the segment by the selected point, or else the last.
    mutating func selectAnySegment() { select(segment: max((point ?? points.count - 1) - 1, 0)) }

    mutating func select(channel index: Int, segment: Int? = nil) {
        channel = index
        point = nil
        island = nil
        select(segment: segment)
    }

    mutating func select(point index: Int?) {
        point = index
        if index != nil { island = nil }
    }

    /// Has the next touch place something, or not after all if it was going to.
    mutating func toggleAdding(_ addition: RiverAddition) {
        adding = isRiver && adding != addition ? addition : nil
        guard adding != nil else { return }
        point = nil
        island = nil
    }

    // MARK: Points

    /// The river with the channel's points changed; the one set or moved is `held`.
    func moving(to points: [CGPoint], held: Int?) -> RiverNetwork {
        guard points != self.points else { return network }
        var channels = network.channels
        if channels.isEmpty {
            channels = [RiverChannel(points: [], brush: newRiver.brush, style: newRiver.style)]
            channels[0].style.seed = Self.newSeed()
        }
        // A new point between two others splits the segment it's in.
        let isNewPoint = points.count > self.points.count
        if isNewPoint, let held, held > 0, held < points.count - 1 { channels[channel].style.splitSegment(held - 1) }
        channels[channel].points = points
        // A branch's first point slides along the channel it leaves.
        if held == 0, let origin = channels[channel].origin,
           let place = RiverNetwork.nearest(to: points[0], in: network.courses[origin.channel]) {
            channels[channel].origin?.mark = place.mark
        }
        return RiverNetwork(isNewPoint ? rejoined(channels) : channels)
    }

    mutating func move(to points: [CGPoint], held: Int?) {
        // A point only tapped is selected, with nothing to undo.
        if points != self.points { add(moving(to: points, held: held)) }
        select(point: held)
    }

    var canRemovePoint: Bool { point != nil && points.count > 2 && !(isBranch && point == 0) }

    mutating func removePoint() {
        guard canRemovePoint, let point else { return }
        var channels = network.channels
        channels[channel].style.removePoint(point, of: points.count)
        channels[channel].points.remove(at: point)
        add(RiverNetwork(rejoined(channels)))
        self.point = nil
    }

    /// Has the channel's branches and islands stay where they were on it, now that its points are
    /// numbered anew.
    private func rejoined(_ channels: [RiverChannel]) -> [RiverChannel] {
        guard !channels[channel].islands.isEmpty || channels.contains(where: { $0.origin?.channel == channel }) else { return channels }
        let course = RiverNetwork(channels).courses[channel]
        var channels = channels
        for (index, island) in channels[channel].islands.enumerated() {
            guard let old = RiverNetwork.place(at: island.mark, in: network.courses[channel]),
                  let place = RiverNetwork.nearest(to: old.point, in: course) else { continue }
            channels[channel].islands[index].mark = place.mark
        }
        return channels.map { branch in
            guard branch.origin?.channel == channel, let place = RiverNetwork.nearest(to: branch.points[0], in: course) else { return branch }
            var branch = branch
            branch.origin?.mark = place.mark
            return branch
        }
    }

    // MARK: Branches

    /// The river with a branch from the place on it nearest `start` to `end`, or without an end to
    /// somewhere natural.
    func branching(from start: CGPoint, to end: CGPoint?) -> RiverNetwork {
        guard let (parent, place) = network.nearest(to: start) else { return network }
        let channel = network.channels[parent]
        let segment = channel.style.segment(place.segment)
        let flow = network.flow(of: parent, at: place)
        let end = end ?? naturalEnd(from: place, of: parent, flow: flow)
        // Heading back up the river it's a stream that joins it; otherwise it carries water away.
        let isJoining = flow.dx * (end.x - place.point.x) + flow.dy * (end.y - place.point.y) < 0
        let width = (segment.width ?? channel.brush.width) * 0.6
        let branch = RiverChannel(
            points: [place.point, end],
            brush: LandBrush(width: max(width, RiverStyle.widths.lowerBound), roughness: segment.roughness ?? channel.brush.roughness),
            style: RiverStyle(
                meander: segment.meander ?? channel.style.meander,
                widthVariation: channel.style.widthVariation(ofSegment: place.segment),
                isReversed: isJoining,
                seed: channel.style.seed + network.channels.count * 97
            ),
            origin: .init(channel: parent, mark: place.mark)
        )
        return RiverNetwork(network.channels + [branch])
    }

    /// Off to either side in turn: upstream, as tributaries join, or near the mouth downstream, as a
    /// delta parts.
    private func naturalEnd(from place: RiverPlace, of parent: Int, flow: CGVector) -> CGPoint {
        let channel = network.channels[parent]
        let isAtMouth = place.segment == channel.style.lastSegment(of: channel.segmentCount)
        let side: Double = network.channels.count { $0.origin?.channel == parent }.isMultiple(of: 2) ? 1 : -1
        let angle = (isAtMouth ? 0.7 : .pi - 0.9) * side
        let direction = CGVector(dx: flow.dx * cos(angle) - flow.dy * sin(angle), dy: flow.dy * cos(angle) + flow.dx * sin(angle))
        return CGPoint(x: place.point.x + direction.dx * 70, y: place.point.y + direction.dy * 70)
    }

    /// Adds the branch and turns the controls to it.
    mutating func addBranch(from start: CGPoint, to end: CGPoint?) {
        adding = nil
        let branched = branching(from: start, to: end)
        guard branched.channels.count > network.channels.count else { return }
        add(branched)
        select(channel: branched.channels.count - 1)
        point = 1
    }

    /// Takes away the branch the controls are for, with any branches of its own.
    mutating func deleteBranch() {
        guard isBranch, let parent = current?.origin?.channel else { return }
        var kept: [RiverChannel] = []
        /// Each channel's place in the new list; nil once it's gone.
        var places: [Int?] = []
        for (index, var branch) in network.channels.enumerated() {
            let origin = branch.origin.map { places[$0.channel] }
            guard index != channel, origin != .some(nil) else {
                places.append(nil)
                continue
            }
            if let origin, let origin { branch.origin?.channel = origin }
            places.append(kept.count)
            kept.append(branch)
        }
        add(RiverNetwork(kept))
        select(channel: parent)
    }

    // MARK: Islands

    /// The river with an island by a point, on whichever channel is nearest; nil if there's no room.
    func placingIsland(at point: CGPoint) -> (network: RiverNetwork, channel: Int)? {
        guard let nearest = network.nearest(to: point)?.channel else { return nil }
        var channels = network.channels
        let channel = channels[nearest]
        let course = RiverCourse.places(through: channel.points, brush: channel.brush, style: channel.style)
        guard let placed = PlacedIsland(near: point, in: course, isReversed: channel.style.isReversed) else { return nil }
        channels[nearest].islands.append(placed.island)
        return (RiverNetwork(channels), nearest)
    }

    /// Adds the island and selects it.
    mutating func addIsland(at point: CGPoint) {
        adding = nil
        guard let placed = placingIsland(at: point) else { return }
        add(placed.network)
        select(channel: placed.channel)
        island = points.isEmpty ? nil : placed.network.channels[placed.channel].islands.count - 1
    }

    /// The river with one of the channel's islands moved or resized.
    func changing(island index: Int, to island: RiverIsland) -> RiverNetwork {
        var channels = network.channels
        channels[channel].islands[index] = island
        return RiverNetwork(channels)
    }

    /// Moves or resizes an island, and selects it. One only tapped is selected, with nothing to undo.
    mutating func change(island index: Int, to new: RiverIsland) {
        if current?.islands[index] != new { add(changing(island: index, to: new)) }
        point = nil
        island = index
    }

    mutating func removeIsland() {
        guard let island else { return }
        var channels = network.channels
        channels[channel].islands.remove(at: island)
        add(RiverNetwork(channels))
        self.island = nil
    }

    // MARK: Settings

    /// The settings of the selected segment, or of the whole channel when none is. Widening is always
    /// one segment's: the last, for a whole channel.
    var settings: RiverSettings {
        guard let current else { return newRiver }
        var shown = RiverSettings(brush: current.brush, style: current.style)
        let widened = segment ?? current.style.lastSegment(of: current.segmentCount)
        shown.style.widening = current.style.widening(ofSegment: widened, of: current.segmentCount)
        shown.style.wideningSpeed = current.style.wideningSpeed(ofSegment: widened)
        guard let segment else { return shown }
        let own = current.style.segment(segment)
        shown.brush.width = own.width ?? current.brush.width
        shown.brush.roughness = own.roughness ?? current.brush.roughness
        shown.style.meander = own.meander ?? current.style.meander
        shown.style.widthVariation = current.style.widthVariation(ofSegment: segment)
        return shown
    }

    /// Changes the settings that differ from those shown. Changes in quick succession, as while
    /// dragging a slider, are undone as one.
    mutating func change(to new: RiverSettings) {
        let old = settings
        guard new != old else { return }
        guard var changed = current else {
            newRiver = new
            RiverSettings.saved = new
            return
        }
        if let segment {
            changed.style.changeSegment(segment) { own in
                if new.brush.width != old.brush.width { own.width = new.brush.width }
                if new.brush.roughness != old.brush.roughness { own.roughness = new.brush.roughness }
                if new.style.meander != old.style.meander { own.meander = new.style.meander }
                if new.style.widthVariation != old.style.widthVariation { own.widthVariation = new.style.widthVariation }
                if new.style.widening != old.style.widening { own.widening = new.style.widening }
                if new.style.wideningSpeed != old.style.wideningSpeed { own.wideningSpeed = new.style.wideningSpeed }
                own.seed = own.seed ?? Self.newSeed()
            }
        } else {
            changeAll(of: &changed, from: old, to: new)
            if isNew, !isBranch { RiverSettings.saved = RiverSettings(brush: changed.brush, style: changed.style) }
        }
        let isSameDrag = Date().timeIntervalSince(settingsChanged) < 1
        set(changed, isSameDrag: isSameDrag)
        settingsChanged = Date()
    }

    /// Changing a channel's widening takes the place of any its last segment has of its own.
    private func changeAll(of channel: inout RiverChannel, from old: RiverSettings, to new: RiverSettings) {
        let own = channel.style
        let last = own.lastSegment(of: channel.segmentCount)
        channel.brush = new.brush
        channel.style = new.style
        channel.style.widening = own.widening
        channel.style.wideningSpeed = own.wideningSpeed
        if new.style.widening != old.style.widening {
            channel.style.widening = new.style.widening
            if channel.segmentCount > 0 { channel.style.changeSegment(last) { $0.widening = nil } }
        }
        if new.style.wideningSpeed != old.style.wideningSpeed {
            channel.style.wideningSpeed = new.style.wideningSpeed
            if channel.segmentCount > 0 { channel.style.changeSegment(last) { $0.wideningSpeed = nil } }
        }
    }

    private mutating func set(_ changed: RiverChannel, isSameDrag: Bool = false) {
        var channels = network.channels
        channels[channel] = changed
        if isSameDrag, undone.isEmpty, steps.last?.isSetting == true { steps.removeLast() }
        add(RiverNetwork(channels))
        steps[steps.count - 1].isSetting = true
    }

    /// Whether the selected segment has any settings of its own.
    var canResetSegment: Bool { segment.map { current?.style.segment($0).isPlain == false } ?? false }

    /// Has the selected segment follow its channel again.
    mutating func resetSegment() {
        guard let segment, var changed = current else { return }
        changed.style.changeSegment(segment) { $0 = RiverSegment() }
        set(changed)
        settingsChanged = .distantPast
    }

    /// Whether it makes any difference which way the channel flows.
    var hasDirection: Bool {
        guard let current else { return false }
        return !current.islands.isEmpty || (0..<current.segmentCount).contains { current.style.widening(ofSegment: $0, of: current.segmentCount) > 0 }
    }

    private static func newSeed() -> Int { Int.random(in: 0..<1_000_000) }
}
