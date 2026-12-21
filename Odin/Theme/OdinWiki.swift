import SwiftUI

// MARK: - Wiki scaffold

/// Shared layout for wiki-style pages (characters, groups, factions, and later locations).
/// - compact: one column: header, key facts, the article, then related panels.
/// - regular: header across the top, article beside a side column of facts and related panels.
/// - wide: contents sidebar (left out when `contents` is empty), article and side column.
/// Without `showsSide`, regular and wide are one readable column, as on a phone.
struct WikiScaffold<Header: View, Facts: View, Article: View, Related: View>: View {
    let layout: LayoutClass
    let contents: [String]
    var showsSide = true
    @ViewBuilder var header: Header
    @ViewBuilder var facts: Facts
    @ViewBuilder var article: Article
    @ViewBuilder var related: Related

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                arranged(proxy)
                    .padding(OdinMetrics.screenPadding)
                    .frame(maxWidth: showsSide ? .infinity : 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func arranged(_ proxy: ScrollViewProxy) -> some View {
        switch showsSide ? layout : .compact {
        case .compact:
            VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
                header
                facts
                article
                related
            }
        case .regular:
            VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) {
                header
                HStack(alignment: .top, spacing: 20) {
                    column { article }
                    column { side }.frame(width: 250)
                }
            }
        case .wide:
            HStack(alignment: .top, spacing: 24) {
                if !contents.isEmpty {
                    ContentsSidebar(sections: contents) { section in
                        withAnimation { proxy.scrollTo(section, anchor: .top) }
                    }
                    .frame(width: 170)
                }
                column {
                    header
                    article
                }
                column { side }.frame(width: 270)
            }
        }
    }

    @ViewBuilder
    private var side: some View {
        facts
        related
    }

    private func column<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Table of contents with roman numerals, for wide layouts. Tapping a section scrolls to the
/// `WikiSection` with that title.
struct ContentsSidebar: View {
    let sections: [String]
    var onSelect: ((String) -> Void)? = nil
    private static let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Contents")
                .odinEngraved(.odinSmallLabel, tracking: 2)
                .foregroundStyle(Color.odinInkFaded)
            OdinHairline()
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                Button { onSelect?(section) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Self.numerals[index % Self.numerals.count])
                            .font(.odinSmallLabel)
                            .foregroundStyle(Color.odinGold)
                            .frame(width: 26, alignment: .trailing)
                        Text(section)
                            .font(.odinBody)
                            .foregroundStyle(index == 0 ? Color.odinForest : Color.odinInk)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }
}

/// A titled article section: heading, gold rule, then prose or custom content.
/// Its title is its scroll id, for the contents sidebar.
struct WikiSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.odinTitle)
                .foregroundStyle(Color.odinInk)
            Rectangle()
                .fill(LinearGradient(colors: [Color.odinGold.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing))
                .frame(height: 0.75)
            content
        }
        .id(title)
    }
}

extension WikiSection where Content == WikiProse {
    init(title: String, paragraphs: [String]) {
        self.init(title: title) { WikiProse(paragraphs: paragraphs) }
    }
}

struct WikiProse: View {
    let paragraphs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.odinBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(Color.odinInk)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Title block for a wiki page: name, epithet and tags.
struct WikiTitleBlock: View {
    let name: String
    let epithet: String
    let tags: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(.odinPageTitle)
                .foregroundStyle(Color.odinInk)
            if !epithet.isEmpty {
                Text(epithet)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(Color.odinGold)
            }
            if !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.self) { OdinChip(text: $0) }
                }
                .padding(.top, 2)
            }
        }
    }
}
