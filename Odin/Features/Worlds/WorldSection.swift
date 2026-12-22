import SwiftUI

/// The parts of a world, each an icon on the world page opening its own list.
enum WorldSection: Hashable, Identifiable {
    case timelines
    case calendars
    case entities(EntityKind)
    case maps

    /// In the order the world page shows them.
    static let all: [WorldSection] = [.timelines, .calendars] + EntityKind.allCases.map(entities) + [.maps]

    var id: Self { self }

    var title: String {
        switch self {
        case .timelines: "Timelines"
        case .calendars: "Calendars"
        case .entities(let kind): kind.pluralTitle
        case .maps: "Maps"
        }
    }

    var systemImage: String {
        switch self {
        case .timelines: "hourglass"
        case .calendars: "calendar"
        case .entities(let kind): kind.systemImage
        case .maps: "map"
        }
    }

    func count(in world: World) -> Int {
        switch self {
        case .timelines: world.timelines?.count ?? 0
        case .calendars: world.calendars?.count ?? 0
        case .entities(let kind): (world.entities ?? []).count { $0.kind == kind }
        case .maps: world.maps?.count ?? 0
        }
    }
}

/// Opens one part of a world.
struct WorldSectionRoute: Hashable {
    let world: World
    let section: WorldSection

    @MainActor @ViewBuilder
    var screen: some View {
        switch section {
        case .timelines: TimelineListView(world: world)
        case .calendars: CalendarListView(world: world)
        case .entities(let kind): EntityListView(world: world, kind: kind)
        case .maps: MapListView(world: world)
        }
    }
}

/// The world page's grid of icons, each with its name and how many the world has.
struct WorldSectionGrid: View {
    let world: World

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
            ForEach(WorldSection.all) { section in
                NavigationLink(value: WorldSectionRoute(world: world, section: section)) { tile(section) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func tile(_ section: WorldSection) -> some View {
        VStack(spacing: 6) {
            Image(systemName: section.systemImage)
                .font(.title2)
                .foregroundStyle(Color.odinGold)
                .frame(height: 32)
            Text(section.title)
                .font(.odinLabel)
                .foregroundStyle(Color.odinInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("\(section.count(in: world))")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        .frame(maxWidth: .infinity)
        .odinCard(padding: 12)
        .contentShape(.rect)
    }
}
