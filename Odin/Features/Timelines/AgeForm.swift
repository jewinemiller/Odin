import SwiftData
import SwiftUI

/// The editable fields of an age, held apart from the model until the form is confirmed.
struct AgeDraft {
    var name = ""
    var era = ""
    var eraBeforeYear = false
    var countsDown = false
    /// Nil while the year field is empty; the form can't be saved until it holds a year.
    var startYear: Int? = 0
    var calendar: WorldCalendar?

    init() {}

    init(_ age: TimelineAge) {
        name = age.name
        era = age.era
        eraBeforeYear = age.eraBeforeYear
        countsDown = age.countsDown
        startYear = age.startYear
        calendar = age.calendar
    }

    var canSave: Bool { startYear != nil }

    /// A new age from the draft, inserted into `context`. An empty name falls back to `defaultName`.
    func makeAge(defaultName: String, in context: ModelContext) -> TimelineAge {
        let age = TimelineAge(name: defaultName)
        context.insert(age)
        apply(to: age, defaultName: defaultName)
        return age
    }

    func apply(to age: TimelineAge, defaultName: String) {
        age.name = name.trimmed.isEmpty ? defaultName : name.trimmed
        age.era = era.trimmed
        age.eraBeforeYear = eraBeforeYear
        age.countsDown = countsDown
        if let startYear { age.startYear = startYear }
        age.calendar = calendar
    }

    /// Takes an era as another age writes and counts it.
    mutating func choose(_ style: EraStyle) {
        era = style.era
        eraBeforeYear = style.eraBeforeYear
        countsDown = style.countsDown
    }

    /// How years will read, e.g. "Dates read as 500 BC, 499 BC, …".
    var preview: String {
        guard let startYear else { return "Enter a starting year." }
        let step = countsDown ? -1 : 1
        let years = [startYear, startYear + step].map {
            TimelineAge.format(year: "\($0)", era: era, eraBeforeYear: eraBeforeYear)
        }
        return "Dates read as \(years.joined(separator: ", ")), …"
    }
}

/// The calendar fields of an age: name, starting year, era label and direction, and the world
/// calendar it uses, if any.
struct AgeFields: View {
    @Binding var draft: AgeDraft
    let namePrompt: String
    /// Eras the timeline's ages already use. No suggestions are shown when empty.
    var suggestedEras: [EraStyle] = []
    /// The world's calendars. The picker is shown only when there are some.
    var calendars: [WorldCalendar] = []

    var body: some View {
        OdinField(label: "Name of the age") {
            TextField(namePrompt, text: $draft.name)
                .odinTextInput()
        }
        HStack(alignment: .top, spacing: 12) {
            OdinField(label: "Starting year") {
                OdinYearField(year: $draft.startYear)
            }
            .frame(width: 140)
            OdinField(label: "Era") {
                TextField("CE, T.A.…", text: $draft.era)
                    .textInputAutocapitalization(.characters)
                    .odinTextInput()
            }
        }
        if !suggestedEras.isEmpty { eraSuggestions }
        if !draft.era.trimmed.isEmpty {
            Picker("Era placement", selection: $draft.eraBeforeYear) {
                Text("After the year").tag(false)
                Text("Before the year").tag(true)
            }
            .pickerStyle(.segmented)
        }
        Toggle(isOn: $draft.countsDown) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Years count down")
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Text("As with BC, years get smaller as time passes")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
        }
        .tint(.odinForest)
        Text(draft.preview)
            .font(.odinCaption)
            .foregroundStyle(draft.canSave ? Color.odinInkFaded : Color.odinEmber)
        if !calendars.isEmpty { calendarPicker }
    }

    private var calendarPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            OdinField(label: "Calendar") {
                Picker("Calendar", selection: $draft.calendar) {
                    Text("Years only").tag(WorldCalendar?.none)
                    ForEach(calendars) { Text($0.displayName).tag(Optional($0)) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("With a calendar, the age's events can fall on a day.")
                .font(.odinCaption)
                .foregroundStyle(Color.odinInkFaded)
        }
    }

    private var eraSuggestions: some View {
        FlowLayout(spacing: 8) {
            ForEach(suggestedEras, id: \.self) { style in
                Button { draft.choose(style) } label: { OdinChip(text: style.era) }
                    .buttonStyle(.plain)
            }
        }
    }
}

/// Adds or edits one age of a timeline.
struct AgeFormSheet: View {
    let title: String
    let confirmTitle: String
    let defaultName: String
    let suggestedEras: [EraStyle]
    var calendars: [WorldCalendar] = []
    /// Offered only when the timeline has another age left to keep.
    var onDelete: (() -> Void)? = nil
    let onSave: (AgeDraft) -> Void

    @State private var draft: AgeDraft
    @State private var isConfirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    init(
        title: String,
        confirmTitle: String,
        defaultName: String,
        suggestedEras: [EraStyle],
        calendars: [WorldCalendar] = [],
        draft: AgeDraft = AgeDraft(),
        onDelete: (() -> Void)? = nil,
        onSave: @escaping (AgeDraft) -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.defaultName = defaultName
        self.suggestedEras = suggestedEras
        self.calendars = calendars
        self.onDelete = onDelete
        self.onSave = onSave
        _draft = State(initialValue: draft)
    }

    var body: some View {
        OdinFormSheet(title: title, confirmTitle: confirmTitle, canConfirm: draft.canSave) {
            onSave(draft)
        } content: {
            AgeFields(draft: $draft, namePrompt: defaultName, suggestedEras: suggestedEras, calendars: calendars)
            if onDelete != nil { deleteButton }
        }
        .presentationDetents([.large])
    }

    private var deleteButton: some View {
        Button("Delete Age", role: .destructive) { isConfirmingDelete = true }
            .font(.odinLabel)
            .foregroundStyle(Color.odinEmber)
            .padding(.top, 8)
            .confirmationDialog("Delete this age?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete Age", role: .destructive) {
                    dismiss()
                    onDelete?()
                }
            } message: {
                Text("Its events are deleted with it.")
            }
    }
}
