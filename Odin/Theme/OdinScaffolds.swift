import SwiftUI

// MARK: - Empty state

/// Shown when a list has nothing in it yet: emblem, a line of explanation, and the action that fills it.
struct OdinEmptyState: View {
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            OdinEmblem(size: 96, color: .odinGold.opacity(0.8))
            Text(title)
                .font(.odinTitle)
                .foregroundStyle(Color.odinInk)
            Text(message)
                .font(.odinBody)
                .foregroundStyle(Color.odinInkFaded)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button(actionTitle, action: action)
                .buttonStyle(.odinPrimary)
                .frame(maxWidth: 300)
                .padding(.top, 6)
        }
        .padding(OdinMetrics.screenPadding)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Form sheet

/// A sheet with Cancel and a confirm action, on parchment, for creating or editing an entry.
struct OdinFormSheet<Content: View>: View {
    let title: String
    let confirmTitle: String
    var canConfirm = true
    let onConfirm: () -> Void
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .odinKeyboardDoneButton()
                    .padding(OdinMetrics.screenPadding)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
            }
            .odinBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle) {
                        onConfirm()
                        dismiss()
                    }
                    .disabled(!canConfirm)
                }
            }
        }
    }
}

/// Name and description fields, shared by every form that names something.
struct NameAndSummaryFields: View {
    @Binding var name: String
    @Binding var summary: String
    let namePrompt: String
    let summaryPrompt: String

    var body: some View {
        OdinField(label: "Name") {
            TextField(namePrompt, text: $name)
                .font(.odinHeadline)
                .submitLabel(.done)
        }
        OdinField(label: "Description") {
            TextField(summaryPrompt, text: $summary, axis: .vertical)
                .lineLimit(3...8)
        }
    }
}

/// A sheet with only a name and a description, such as for a world.
struct NameAndSummarySheet: View {
    let title: String
    let confirmTitle: String
    let namePrompt: String
    let summaryPrompt: String
    let onSave: (_ name: String, _ summary: String) -> Void

    @State private var name: String
    @State private var summary: String

    init(
        title: String,
        confirmTitle: String,
        namePrompt: String,
        summaryPrompt: String,
        name: String = "",
        summary: String = "",
        onSave: @escaping (_ name: String, _ summary: String) -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.namePrompt = namePrompt
        self.summaryPrompt = summaryPrompt
        self.onSave = onSave
        _name = State(initialValue: name)
        _summary = State(initialValue: summary)
    }

    var body: some View {
        OdinFormSheet(title: title, confirmTitle: confirmTitle, canConfirm: !name.trimmed.isEmpty) {
            onSave(name.trimmed, summary.trimmed)
        } content: {
            NameAndSummaryFields(name: $name, summary: $summary, namePrompt: namePrompt, summaryPrompt: summaryPrompt)
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Keyboard

extension View {
    /// A Done button in a bar across the top of the keyboard, which puts the keyboard away.
    /// Apply once per editing screen, on the view that holds its text fields.
    func odinKeyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done", action: dismissKeyboard)
                    .font(.odinLabel)
            }
        }
    }
}

/// Ends editing in whichever text field has focus.
@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

// MARK: - Width

extension View {
    /// Keeps reading-width content from stretching across a wide screen.
    func odinReadableWidth(_ maxWidth: CGFloat = 760) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}
