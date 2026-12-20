import SwiftUI

/// The design mockups, reachable from the home screen while the real features are built.
enum MockupPage: String, CaseIterable, Identifiable, Hashable {
    case chronicle, map, character, location, event

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chronicle: "Chronicle"
        case .map: "Map Drawing"
        case .character: "Character Sketch"
        case .location: "Location"
        case .event: "Important Event"
        }
    }

    var detail: String {
        switch self {
        case .chronicle: "Ages and events along a timeline, with an editor."
        case .map: "Draw coasts, raise mountains, found cities."
        case .character: "A written portrait, facts and ties to others."
        case .location: "A gazetteer entry with its place on the map."
        case .event: "What happened, why, and what followed."
        }
    }

    var systemImage: String {
        switch self {
        case .chronicle: "hourglass"
        case .map: "map"
        case .character: "person.text.rectangle"
        case .location: "building.columns"
        case .event: "flame"
        }
    }

    @MainActor @ViewBuilder
    var screen: some View {
        switch self {
        case .chronicle: ChronicleMockup()
        case .map: MapMockup()
        case .character: CharacterMockup()
        case .location: LocationMockup()
        case .event: EventMockup()
        }
    }
}

/// A row on the home screen that opens a mockup.
struct MockupRow: View {
    let page: MockupPage

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: page.systemImage)
                .font(.title3)
                .foregroundStyle(Color.odinGold)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).font(.odinHeadline).foregroundStyle(Color.odinInk)
                Text(page.detail).font(.odinCaption).foregroundStyle(Color.odinInkFaded)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
        .odinCard(padding: 14)
    }
}
