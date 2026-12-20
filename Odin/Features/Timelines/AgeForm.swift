import SwiftUI

/// The editable fields of an age, held apart from the model until the form is confirmed.
struct AgeDraft {
    var name = ""
    var era = ""
    var eraBeforeYear = false
    var countsDown = false
    var startYear = 1

    init() {}

    init(_ age: TimelineAge) {
        name = age.name
        era = age.era
        eraBeforeYear = age.eraBeforeYear
        countsDown = age.countsDown
        startYear = age.startYear
    }

    /// A new age from the draft. An empty name falls back to `defaultName`.
    func makeAge(defaultName: String) -> TimelineAge {
        let age = TimelineAge(name: defaultName)
        apply(to: age, defaultName: defaultName)
        return age
    }

    func apply(to age: TimelineAge, defaultName: String) {
        age.name = name.trimmed.isEmpty ? defaultName : name.trimmed
        age.era = era.trimmed
        age.eraBeforeYear = eraBeforeYear
        age.countsDown = countsDown
        age.startYear = startYear
    }

    /// Fills in one of the real-calendar eras with the way it is conventionally written.
    mutating func choose(_ commonEra: String) {
        era = commonEra
        eraBeforeYear = commonEra == "AD"
        countsDown = commonEra == "BC" || commonEra == "BCE"
    }

    /// How years will read, e.g. "Dates read as 500 BC, 499 BC, …".
    var preview: String {
        let step = countsDown ? -1 : 1
        let years = [startYear, startYear + step].map {
            TimelineAge.format(year: "\($0)", era: era, eraBeforeYear: eraBeforeYear)
        }
        return "Dates read as \(years.joined(separator: ", ")), …"
    }
}

/// The calendar fields of an age: name, starting year, era label and direction.
struct AgeFields: View {
    @Binding var draft: AgeDraft
    let namePrompt: String

    private static let commonEras = ["CE", "BCE", "AD", "BC"]

    var body: some View {
        OdinField(label: "Name of the age") {
            TextField(namePrompt, text: $draft.name)
        }
        HStack(alignment: .top, spacing: 12) {
            OdinField(label: "Starting year") {
                TextField("1", value: $draft.startYear, format: .number.grouping(.never))
                    .keyboardType(.numbersAndPunctuation)
            }
            .frame(width: 140)
            OdinField(label: "Era") {
                TextField("CE, T.A.…", text: $draft.era)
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
            .foregroundStyle(Color.odinInkFaded)
    }

    private var eraSuggestions: some View {
        FlowLayout(spacing: 8) {
            ForEach(Self.commonEras, id: \.self) { era in
                Button { draft.choose(era) } label: { OdinChip(text: era) }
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
        draft: AgeDraft = AgeDraft(),
        onDelete: (() -> Void)? = nil,
        onSave: @escaping (AgeDraft) -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.defaultName = defaultName
        self.onDelete = onDelete
        self.onSave = onSave
        _draft = State(initialValue: draft)
    }

    var body: some View {
        OdinFormSheet(title: title, confirmTitle: confirmTitle) {
            onSave(draft)
        } content: {
            AgeFields(draft: $draft, namePrompt: defaultName)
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
