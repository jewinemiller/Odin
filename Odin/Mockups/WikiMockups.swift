import SwiftUI

// MARK: - Character

/// Character sketch: a written portrait, facts at a glance, and ties to others.
struct CharacterMockup: View {
    private let c = MockData.character

    var body: some View {
        AdaptiveLayout { layout in
            WikiScaffold(
                layout: layout,
                contents: ["Appearance", "Temperament", "History", "Relationships", "Appears In"]
            ) {
                HStack(alignment: .center, spacing: 18) {
                    OdinMonogram(name: c.name, size: layout == .compact ? 76 : 96)
                    WikiTitleBlock(name: c.name, epithet: c.epithet, tags: c.tags)
                }
            } facts: {
                OdinInfobox(title: "At a Glance", rows: c.facts)
            } article: {
                WikiSection(title: "Appearance", paragraphs: [c.appearance])
                WikiSection(title: "Temperament", paragraphs: [c.temperament])
                WikiSection(title: "History", paragraphs: c.history)
            } related: {
                RelationsPanel(title: "Relationships", relations: c.relations)
                AppearsInPanel(events: ["The Long Winter", "The Breaking of the Ember Gate", "Coronation of Queen Ysolde"])
            }
        }
        .wikiChrome(title: "Character")
    }
}

// MARK: - Location

/// Location entry: a crop of the world map as a banner, then the gazetteer.
struct LocationMockup: View {
    private let l = MockData.location

    var body: some View {
        AdaptiveLayout { layout in
            WikiScaffold(
                layout: layout,
                contents: ["Geography", "History", "Culture", "Notable Residents", "Events Here"]
            ) {
                VStack(alignment: .leading, spacing: 16) {
                    MapArtwork(focus: CGPoint(x: 640, y: 430), zoom: 1.7, selected: l.name)
                        .frame(height: layout == .compact ? 190 : 230)
                        .overlay(alignment: .bottomTrailing) {
                            Label("Open on map", systemImage: "map")
                                .font(.odinChip)
                                .foregroundStyle(Color.odinForest)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.odinVellum.opacity(0.95), in: .capsule)
                                .padding(12)
                        }
                        .mapPlateFrame()
                    WikiTitleBlock(name: l.name, epithet: l.epithet, tags: l.tags)
                }
            } facts: {
                OdinInfobox(title: "Gazetteer", rows: l.facts)
            } article: {
                WikiSection(title: "Geography", paragraphs: [l.geography])
                WikiSection(title: "History", paragraphs: [l.history])
                WikiSection(title: "Culture", paragraphs: [l.culture])
            } related: {
                OdinPanel(title: "Notable Residents") {
                    FlowLayout(spacing: 6) {
                        ForEach(l.residents, id: \.self) { OdinChip(text: $0, systemImage: "person") }
                    }
                }
                AppearsInPanel(title: "Events Here", events: ["Founding of Haldor's Reach", "The Breaking of the Ember Gate", "Coronation of Queen Ysolde"])
            }
        }
        .wikiChrome(title: "Location")
    }
}

// MARK: - Event

/// An important event: what happened, why, what followed, and where it sits in time.
struct EventMockup: View {
    private let e = MockData.eventDetail
    private let event = MockData.featuredEvent

    var body: some View {
        AdaptiveLayout { layout in
            WikiScaffold(
                layout: layout,
                contents: ["Account", "Causes", "Consequences", "Participants", "In the Chronicle"]
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        TurningPointBadge()
                        Text(e.when)
                            .odinEngraved(.odinSmallLabel, tracking: 1.5)
                            .foregroundStyle(Color.odinGold)
                    }
                    Text(event.title)
                        .font(.odinPageTitle)
                        .foregroundStyle(Color.odinInk)
                    Label(event.place, systemImage: "mappin.and.ellipse")
                        .font(.odinBody)
                        .foregroundStyle(Color.odinForest)
                    OrnamentDivider().padding(.top, 6)
                }
            } facts: {
                OdinInfobox(title: "Record", rows: e.facts)
            } article: {
                WikiSection(title: "Account", paragraphs: e.summary)
                WikiSection(title: "Causes") { OdinBulletList(items: e.causes) }
                WikiSection(title: "Consequences") { OdinBulletList(items: e.consequences) }
            } related: {
                RelationsPanel(title: "Participants", relations: e.participants)
                ChronicleNeighbours()
            }
        }
        .wikiChrome(title: "Event")
    }
}

// MARK: - Shared panels

private struct RelationsPanel: View {
    let title: String
    let relations: [MockData.Relation]

    var body: some View {
        OdinPanel(title: title) {
            VStack(spacing: 12) {
                ForEach(relations) { relation in
                    OdinLinkRow(title: relation.name, subtitle: relation.role)
                    if relation.id != relations.last?.id { OdinHairline() }
                }
            }
        }
    }
}

private struct AppearsInPanel: View {
    var title = "Appears In"
    let events: [String]

    var body: some View {
        OdinPanel(title: title) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(events, id: \.self) { name in
                    let event = MockData.events.first { $0.title == name }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event?.year ?? "")
                            .font(.odinSmallLabel)
                            .foregroundStyle(Color.odinGold)
                        Text(name)
                            .font(.odinBody)
                            .foregroundStyle(Color.odinForest)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// The events either side of this one, on a short stretch of timeline rail.
private struct ChronicleNeighbours: View {
    private var neighbours: [MockData.Event] {
        let all = MockData.events
        guard let i = all.firstIndex(where: { $0.id == MockData.featuredEvent.id }) else { return [] }
        return Array(all[max(i - 1, 0)...min(i + 1, all.count - 1)])
    }

    var body: some View {
        OdinPanel(title: "In the Chronicle") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(neighbours) { event in
                    let isCurrent = event.id == MockData.featuredEvent.id
                    HStack(alignment: .top, spacing: 10) {
                        TimelineRail(isTurningPoint: isCurrent, isHighlighted: isCurrent, nodeOffset: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.year)
                                .font(.odinSmallLabel)
                                .foregroundStyle(Color.odinGold)
                            Text(event.title)
                                .font(isCurrent ? .odinHeadline : .odinBody)
                                .foregroundStyle(isCurrent ? Color.odinInk : Color.odinForest)
                        }
                        .padding(.bottom, 14)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
