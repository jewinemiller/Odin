import SwiftUI

// MARK: - Panel

/// A titled card. The building block for infoboxes, side panels and editors.
struct OdinPanel<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .odinEngraved(.odinSmallLabel, tracking: 2)
                .foregroundStyle(Color.odinInkFaded)
            content
        }
        .odinCard()
    }
}

// MARK: - Infobox

struct InfoRow: Identifiable {
    var id: String { label }
    let label: String
    let value: String
    /// Shows the value as a link (forest, with a chevron) that calls the infobox's `onSelect`.
    var isLink = false
}

/// Wiki-style key facts, label above value, separated by hairlines.
struct OdinInfobox: View {
    let title: String
    let rows: [InfoRow]
    var onSelect: ((InfoRow) -> Void)? = nil

    var body: some View {
        OdinPanel(title: title) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label)
                            .odinEngraved(.odinSmallLabel, tracking: 1.2)
                            .foregroundStyle(Color.odinGold)
                        value(of: row)
                    }
                    if row.id != rows.last?.id { OdinHairline() }
                }
            }
        }
    }

    @ViewBuilder
    private func value(of row: InfoRow) -> some View {
        let text = Text(row.value)
            .font(.odinBody)
            .fixedSize(horizontal: false, vertical: true)
        if row.isLink, let onSelect {
            Button { onSelect(row) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    text
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                }
                .foregroundStyle(Color.odinForest)
            }
            .buttonStyle(.plain)
        } else {
            text.foregroundStyle(Color.odinInk)
        }
    }
}

struct OdinHairline: View {
    var body: some View {
        Rectangle()
            .fill(Color.odinGold.opacity(0.3))
            .frame(height: 0.5)
    }
}

// MARK: - Chip

/// A small capsule for tags and links to other entries.
struct OdinChip: View {
    let text: String
    var systemImage: String? = nil
    var isAddButton = false

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2)
            }
            Text(text).font(.odinChip)
        }
        .foregroundStyle(isAddButton ? Color.odinInkFaded : Color.odinForest)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.odinVellum, in: .capsule)
        .overlay(chipBorder)
    }

    @ViewBuilder
    private var chipBorder: some View {
        if isAddButton {
            Capsule().strokeBorder(Color.odinInkGhost, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
        } else {
            Capsule().strokeBorder(Color.odinGold.opacity(0.55), lineWidth: 0.75)
        }
    }
}

// MARK: - Field

/// A labelled input well for editors.
struct OdinField<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .odinEngraved(.odinSmallLabel, tracking: 1.5)
                .foregroundStyle(Color.odinInkFaded)
            content
                .font(.odinBody)
                .foregroundStyle(Color.odinInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.odinParchment, in: .rect(cornerRadius: OdinMetrics.cornerRadius - 2))
                .overlay(
                    RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius - 2)
                        .strokeBorder(Color.odinGold.opacity(0.4), lineWidth: 0.75)
                )
                .odinDoneSeal()
        }
    }
}

// MARK: - Monogram

/// A wax-seal style monogram, standing in for portraits and crests.
struct OdinMonogram: View {
    let name: String
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(Color.odinVellum)
            Circle().strokeBorder(Color.odinGold, lineWidth: max(size / 40, 1))
            Circle().strokeBorder(Color.odinGold.opacity(0.4), lineWidth: 0.75).padding(size * 0.07)
            Text(Self.initials(of: name))
                .font(.system(size: size * 0.36, weight: .semibold, design: .serif))
                .foregroundStyle(Color.odinForest)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// First letters of the first two significant words: "Ysolde of the Vale" → "YV".
    static func initials(of name: String) -> String {
        let skipped: Set<String> = ["the", "of", "a"]
        let words = name.split(separator: " ").filter { !skipped.contains($0.lowercased()) }
        return words.prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

// MARK: - Link row

/// A tappable row pointing at another entry: monogram, name and a short role.
struct OdinLinkRow: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            OdinMonogram(name: title, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.odinHeadline).foregroundStyle(Color.odinInk)
                Text(subtitle).font(.odinCaption).foregroundStyle(Color.odinInkFaded)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
    }
}

// MARK: - Bullets

/// A list with small gold diamonds as bullets.
struct OdinBulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Diamond()
                        .fill(Color.odinGold)
                        .frame(width: 6, height: 6)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    Text(item)
                        .font(.odinBody)
                        .foregroundStyle(Color.odinInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Badge

/// Marks an event as a turning point in the chronicle.
struct TurningPointBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Diamond().fill(Color.odinGold).frame(width: 8, height: 8)
            Text("Turning Point")
                .odinEngraved(.odinSmallLabel, tracking: 1.5)
                .foregroundStyle(Color.odinInk)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.odinGold.opacity(0.14), in: .capsule)
        .overlay(Capsule().strokeBorder(Color.odinGold.opacity(0.7), lineWidth: 0.75))
    }
}

// MARK: - Year field

/// A whole-number year entry that can be emptied while typing. `year` is nil while the text
/// isn't a year (empty, or only "-"), so forms can refuse to save. Accepts digits and a leading minus.
struct OdinYearField: View {
    @Binding var year: Int?
    var prompt = "0"

    @State private var text: String

    init(year: Binding<Int?>, prompt: String = "0") {
        _year = year
        self.prompt = prompt
        _text = State(initialValue: year.wrappedValue.map(String.init) ?? "")
    }

    var body: some View {
        TextField(prompt, text: $text)
            .keyboardType(.numbersAndPunctuation)
            .odinTextInput()
            .onChange(of: text) { _, new in accept(new) }
    }

    private func accept(_ input: String) {
        let cleaned = Self.sanitize(input)
        if cleaned != input { text = cleaned }
        year = Int(cleaned)
    }

    /// Keeps digits, plus a minus sign only at the start.
    private static func sanitize(_ input: String) -> String {
        let isNegative = input.hasPrefix("-")
        let digits = input.filter(\.isASCII).filter(\.isNumber)
        return isNegative ? "-" + digits : digits
    }
}
