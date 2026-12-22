import PencilKit
import SwiftData
import SwiftUI

/// Every map of a world and its locations.
struct MapListView: View {
    let world: World

    var body: some View {
        OdinListPage(title: "Maps") {
            if world.sortedMaps.isEmpty {
                Text("Draw the whole world, or one of its locations, with Apple Pencil or a finger.")
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            MapGallery(world: world, maps: world.sortedMaps)
        }
    }
}

/// On a location's page: the maps of it.
struct LocationMapsPanel: View {
    let location: Entity

    var body: some View {
        if let world = location.world {
            OdinPanel(title: "Maps") {
                MapGallery(world: world, location: location, maps: location.sortedMaps)
            }
        }
    }
}

/// Map cards, each opening the map for drawing, and a button to draw a new one.
private struct MapGallery: View {
    let world: World
    /// What a new map is of; nil for the whole world.
    var location: Entity? = nil
    let maps: [WorldMap]

    @Environment(\.modelContext) private var context
    @State private var openMap: WorldMap?
    @State private var pendingDelete: WorldMap?

    var body: some View {
        VStack(spacing: 16) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 16) {
                ForEach(maps) { map in
                    Button { openMap = map } label: { MapCard(map: map) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete Map", systemImage: "trash", role: .destructive) { pendingDelete = map }
                        }
                }
            }
            Button("Draw a Map") { openMap = world.addMap(of: location, context: context) }
                .buttonStyle(.odinSecondary)
                .frame(maxWidth: 300)
                .frame(maxWidth: .infinity)
        }
        .fullScreenCover(item: $openMap) { MapEditor(map: $0) }
        .confirmationDialog(
            "Delete this map of \(pendingDelete?.title ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Map", role: .destructive) {
                if let pendingDelete { context.delete(pendingDelete) }
                pendingDelete = nil
            }
        } message: {
            Text("The drawing can't be recovered.")
        }
    }
}

/// A map's drawing, with what it's of beneath.
private struct MapCard: View {
    let map: WorldMap

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MapThumbnail(map: map)
            VStack(alignment: .leading, spacing: 2) {
                Text(map.title)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Text(map.subtitle)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            .lineLimit(1)
        }
        .contentShape(.rect)
    }
}

/// A small picture of a map, redrawn when the map changes.
private struct MapThumbnail: View {
    let map: WorldMap

    @State private var image: UIImage?

    var body: some View {
        Color.odinVellum
            .aspectRatio(MapPage.size, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFit() }
            }
            .mapPlateFrame()
            .task(id: map.updatedAt) { image = await Self.render(map.drawingData) }
    }

    /// Draws off the main thread, as large drawings take a moment.
    @concurrent
    private static func render(_ data: Data?) async -> UIImage? {
        guard data != nil, let drawing = MapPage.drawing(from: data) else { return nil }
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: CGRect(origin: .zero, size: MapPage.size), scale: 1)
        }
        return image
    }
}
