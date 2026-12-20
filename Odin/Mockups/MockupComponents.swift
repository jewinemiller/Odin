import SwiftUI

// MARK: - Wiki scaffold

/// Shared layout for wiki-style pages (characters, locations, events).
/// - compact: one column: header, key facts, the article, then related panels.
/// - regular: header across the top, article beside a side column of facts and related panels.
/// - wide: contents sidebar, article and side column.
struct WikiScaffold<Header: View, Facts: View, Article: View, Related: View>: View {
    let layout: LayoutClass
    let contents: [String]
    @ViewBuilder var header: Header
    @ViewBuilder var facts: Facts
    @ViewBuilder var article: Article
    @ViewBuilder var related: Related

    var body: some View {
        ScrollView {
            arranged
                .padding(OdinMetrics.screenPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var arranged: some View {
        switch layout {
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
                ContentsSidebar(sections: contents).frame(width: 170)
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

/// Table of contents with roman numerals, for wide layouts.
struct ContentsSidebar: View {
    let sections: [String]
    private static let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Contents")
                .odinEngraved(.odinSmallLabel, tracking: 2)
                .foregroundStyle(Color.odinInkFaded)
            OdinHairline()
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Self.numerals[index % Self.numerals.count])
                        .font(.odinSmallLabel)
                        .foregroundStyle(Color.odinGold)
                        .frame(width: 26, alignment: .trailing)
                    Text(section)
                        .font(.odinBody)
                        .foregroundStyle(index == 0 ? Color.odinForest : Color.odinInk)
                }
            }
        }
        .padding(.top, 6)
    }
}

/// A titled article section: heading, gold rule, then prose or custom content.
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
            Text(epithet)
                .font(.system(.title3, design: .serif).italic())
                .foregroundStyle(Color.odinGold)
            FlowLayout(spacing: 6) {
                ForEach(tags, id: \.self) { OdinChip(text: $0) }
            }
            .padding(.top, 2)
        }
    }
}

// MARK: - Timeline rail

/// The vertical line and node to the left of a chronicle entry.
struct TimelineRail: View {
    var isTurningPoint = false
    var isHighlighted = false
    var nodeOffset: CGFloat = 18

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Color.odinGold.opacity(0.5))
                .frame(width: 1)
            node.padding(.top, nodeOffset)
        }
        .frame(width: 22)
    }

    @ViewBuilder
    private var node: some View {
        if isTurningPoint {
            Diamond()
                .fill(Color.odinGold)
                .overlay(Diamond().stroke(Color.odinInk.opacity(0.6), lineWidth: 0.75))
                .frame(width: 15, height: 15)
        } else {
            Circle()
                .fill(isHighlighted ? Color.odinForest : Color.odinVellum)
                .overlay(Circle().strokeBorder(Color.odinGold, lineWidth: 1.25))
                .frame(width: 11, height: 11)
        }
    }
}

// MARK: - Toolbar

extension View {
    /// Inline serif title plus a trailing edit action, shared by the wiki pages.
    func wikiChrome(title: String) -> some View {
        self
            .odinBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", systemImage: "pencil") {}
                }
            }
    }
}
