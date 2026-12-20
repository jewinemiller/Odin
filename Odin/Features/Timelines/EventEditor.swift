import SwiftData
import SwiftUI

/// Edit mode of an event page. Changes save as you type.
struct EventEditorForm: View {
    @Bindable var event: TimelineEvent
    /// False while the year field is empty. The event keeps its last year until a new one is typed.
    @Binding var hasValidYear: Bool
    /// The cursor in the Account field, watched by the page for `!` mentions. Nil when the field isn't being edited.
    @Binding var accountSelection: TextSelection?
    let onDelete: () -> Void

    @State private var isConfirmingDelete = false
    @State private var isYearEmpty = false

    private var era: String { event.age?.era ?? "" }
    private var eraBeforeYear: Bool { event.age?.eraBeforeYear ?? false }
    private var ages: [TimelineAge] { event.timeline?.sortedAges ?? [] }

    /// Writes only real years to the event, and reports when the field holds none.
    private var year: Binding<Int?> {
        Binding(
            get: { event.year },
            set: { newYear in
                if let newYear { event.moveToYear(newYear) }
                isYearEmpty = newYear == nil
                hasValidYear = !isYearEmpty
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            titleField
            agePicker
            HStack(alignment: .top, spacing: 12) {
                OdinField(label: "Year") { yearField }
                    .frame(width: era.isEmpty ? 110 : 160)
                OdinField(label: "When") {
                    TextField("Late autumn", text: $event.dateDetail)
                        .odinTextInput()
                }
            }
            if isYearEmpty {
                Text("Enter a year for this event.")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinEmber)
            }
            accountField
            turningPointToggle
            Button("Delete Event", role: .destructive) { isConfirmingDelete = true }
                .font(.odinLabel)
                .foregroundStyle(Color.odinEmber)
        }
        .confirmationDialog("Delete this event?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Event", role: .destructive, action: onDelete)
        }
    }

    // MARK: Fields

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 6) {
            OdinField(label: "Title") {
                TextField("What happened", text: $event.title)
                    .font(.odinHeadline)
                    .odinTextInput()
            }
            referenceHint
        }
    }

    /// The name other accounts use to link here, as it will be once editing ends.
    @ViewBuilder
    private var referenceHint: some View {
        if let world = event.timeline?.world {
            let name = EventReferences.uniqueName(for: event, in: world)
            if !name.isEmpty {
                Text("Link to it from other accounts with !\(name)")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
        }
    }

    private var accountField: some View {
        OdinField(label: "Account") {
            TextField(
                "What happened, and why it mattered. Type ! to link another event.",
                text: $event.summary,
                selection: $accountSelection,
                axis: .vertical
            )
            .lineLimit(8...20)
            .odinTextInput { focused in
                if !focused { accountSelection = nil }
            }
        }
    }

    private var turningPointToggle: some View {
        Toggle(isOn: $event.isTurningPoint) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Turning point")
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Text("Marked in gold on the timeline")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
        }
        .tint(.odinForest)
    }

    /// Moving to another age places the event last among that age's events of the same year.
    private var ageSelection: Binding<TimelineAge?> {
        Binding(
            get: { event.age },
            set: { newAge in
                guard newAge != event.age else { return }
                event.age = newAge
                event.orderInYear = newAge?.nextOrder(inYear: event.year, excluding: event) ?? 0
            }
        )
    }

    /// Moves the event between ages. Shown only when the timeline has more than one.
    @ViewBuilder
    private var agePicker: some View {
        if ages.count > 1 {
            OdinField(label: "Age") {
                Picker("Age", selection: ageSelection) {
                    ForEach(ages) { age in
                        Text(age.displayName).tag(Optional(age))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// The year, with the age's era written on the side it is read.
    private var yearField: some View {
        HStack(spacing: 6) {
            if eraBeforeYear { eraLabel }
            OdinYearField(year: year, prompt: "Year")
            if !eraBeforeYear { eraLabel }
        }
    }

    @ViewBuilder
    private var eraLabel: some View {
        if !era.isEmpty {
            Text(era)
                .foregroundStyle(Color.odinInkFaded)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// The toolbar button that switches an event page between reading and editing.
struct EventEditButton: View {
    @Binding var isEditing: Bool
    /// Editing can't end while the event has no year.
    var canFinish = true

    var body: some View {
        if isEditing {
            Button("Done", systemImage: "checkmark") {
                dismissKeyboard()
                isEditing = false
            }
            .disabled(!canFinish)
        } else {
            Button("Edit") { isEditing = true }
        }
    }
}
