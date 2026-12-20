import SwiftData
import SwiftUI

/// Edits an event in place. Changes save as you type.
struct EventEditorForm: View {
    @Bindable var event: TimelineEvent
    let onDelete: () -> Void

    @State private var isConfirmingDelete = false

    private var era: String { event.age?.era ?? "" }
    private var eraBeforeYear: Bool { event.age?.eraBeforeYear ?? false }
    private var ages: [TimelineAge] { event.timeline?.sortedAges ?? [] }

    /// Moves the event between ages. Shown only when the timeline has more than one.
    @ViewBuilder
    private var agePicker: some View {
        if ages.count > 1 {
            OdinField(label: "Age") {
                Picker("Age", selection: $event.age) {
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
            TextField("Year", value: $event.year, format: .number.grouping(.never))
                .keyboardType(.numbersAndPunctuation)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            OdinField(label: "Title") {
                TextField("What happened", text: $event.title)
                    .font(.odinHeadline)
            }
            agePicker
            HStack(alignment: .top, spacing: 12) {
                OdinField(label: "Year") { yearField }
                    .frame(width: era.isEmpty ? 110 : 160)
                OdinField(label: "When, more exactly") {
                    TextField("Late autumn", text: $event.dateDetail)
                }
            }
            OdinField(label: "Account") {
                TextField("What happened, and why it mattered", text: $event.summary, axis: .vertical)
                    .lineLimit(5...14)
            }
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
            Button("Delete Event", role: .destructive) { isConfirmingDelete = true }
                .font(.odinLabel)
                .foregroundStyle(Color.odinEmber)
        }
        .confirmationDialog("Delete this event?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Event", role: .destructive, action: onDelete)
        }
    }
}

/// The phone presentation of the event editor.
struct EventEditorSheet: View {
    let event: TimelineEvent
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                EventEditorForm(event: event) {
                    dismiss()
                    onDelete()
                }
                .padding(OdinMetrics.screenPadding)
            }
            .odinBackground()
            .navigationTitle(event.title.isEmpty ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
