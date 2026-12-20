import SwiftUI

/// The editable fields of a timeline, held apart from the model until the form is confirmed.
struct TimelineDraft {
    var name = ""
    var summary = ""
    var startYear = 1
    var era = ""
    var eraBeforeYear = false

    init() {}

    init(_ timeline: Timeline) {
        name = timeline.name
        summary = timeline.summary
        startYear = timeline.startYear
        era = timeline.era
        eraBeforeYear = timeline.eraBeforeYear
    }

    func apply(to timeline: Timeline) {
        timeline.name = name.trimmed
        timeline.summary = summary.trimmed
        timeline.startYear = startYear
        timeline.era = era.trimmed
        timeline.eraBeforeYear = eraBeforeYear
    }

    /// How the starting year will read on the timeline, e.g. "1066 CE".
    var startPreview: String {
        Timeline.format(year: "\(startYear)", era: era, eraBeforeYear: eraBeforeYear)
    }
}

/// Creates or edits a timeline: its name and description, and its calendar.
struct TimelineFormSheet: View {
    let title: String
    let confirmTitle: String
    let onSave: (TimelineDraft) -> Void

    @State private var draft: TimelineDraft

    private static let commonEras = ["CE", "BCE", "AD", "BC"]

    init(title: String, confirmTitle: String, draft: TimelineDraft = TimelineDraft(), onSave: @escaping (TimelineDraft) -> Void) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.onSave = onSave
        _draft = State(initialValue: draft)
    }

    var body: some View {
        OdinFormSheet(title: title, confirmTitle: confirmTitle, canConfirm: !draft.name.trimmed.isEmpty) {
            onSave(draft)
        } content: {
            NameAndSummaryFields(
                name: $draft.name,
                summary: $draft.summary,
                namePrompt: "The Reckoning of the March",
                summaryPrompt: "Whose history this timeline follows"
            )
            OdinSectionHeader(title: "Calendar")
            calendarFields
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var calendarFields: some View {
        HStack(alignment: .top, spacing: 12) {
            OdinField(label: "Starting year") {
                TextField("1", value: $draft.startYear, format: .number.grouping(.never))
                    .keyboardType(.numbersAndPunctuation)
            }
            .frame(width: 140)
            OdinField(label: "Era") {
                TextField("CE, Third Age…", text: $draft.era)
                    .textInputAutocapitalization(.characters)
            }
        }
        eraSuggestions
        if !draft.era.trimmed.isEmpty {
            Picker("Era placement", selection: $draft.eraBeforeYear) {
                Text("After the year").tag(false)
                Text("Before the year").tag(true)
            }
            .pickerStyle(.segmented)
        }
        Text("Dates read as \(draft.startPreview)")
            .font(.odinCaption)
            .foregroundStyle(Color.odinInkFaded)
    }

    /// One-tap eras from real calendars. AD is conventionally written before the year.
    private var eraSuggestions: some View {
        FlowLayout(spacing: 8) {
            ForEach(Self.commonEras, id: \.self) { era in
                Button { choose(era) } label: { OdinChip(text: era) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func choose(_ era: String) {
        draft.era = era
        draft.eraBeforeYear = era == "AD"
    }
}
