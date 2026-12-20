import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OdinMetrics.sectionSpacing) {
                    header
                    OrnamentDivider()
                    OdinSectionHeader(title: "Your Realms")
                    PlaceholderCard(
                        title: "Worlds",
                        detail: "Maps, peoples, histories and the lore that binds them.",
                        systemImage: "map"
                    )
                    PlaceholderCard(
                        title: "Stories",
                        detail: "Tales told in the worlds you have shaped.",
                        systemImage: "book.closed"
                    )
                    actions
                    OdinSectionHeader(title: "Design Mockups")
                        .padding(.top, 8)
                    ForEach(MockupPage.allCases) { page in
                        NavigationLink(value: page) { MockupRow(page: page) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(OdinMetrics.screenPadding)
            }
            .odinBackground()
            .navigationDestination(for: MockupPage.self) { $0.screen }
        }
        .task { await runSnapshotsIfRequested() }
    }

    private func runSnapshotsIfRequested() async {
        #if DEBUG
        if MockupSnapshotter.isRequested { await MockupSnapshotter.run() }
        #endif
    }

    private var header: some View {
        VStack(spacing: 12) {
            OdinEmblem(size: 140)
            Text("Odin")
                .font(.odinDisplay)
                .tracking(6)
                .foregroundStyle(Color.odinInk)
            Text("Shape worlds. Tell their tales.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
        .padding(.top, 24)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button("Forge a New World") {}
                .buttonStyle(.odinPrimary)
            Button("Begin a Story") {}
                .buttonStyle(.odinSecondary)
        }
        .padding(.top, 8)
    }
}

/// Stand-in for a feature that hasn't been built yet.
private struct PlaceholderCard: View {
    let title: String
    let detail: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(Color.odinGold)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.odinTitle)
                    .foregroundStyle(Color.odinInk)
                Text(detail)
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
                Text("Coming soon")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkGhost)
                    .padding(.top, 2)
            }
        }
        .odinCard()
    }
}

#Preview {
    ContentView()
}
