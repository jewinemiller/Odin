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

// MARK: - List page

/// A world's page, or one listing a part of it: a titled, scrolling column on parchment.
struct OdinListPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OdinMetrics.sectionSpacing) { content }
                .padding(OdinMetrics.screenPadding)
                .odinReadableWidth(900)
        }
        .odinBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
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
                .odinTextInput()
        }
        OdinField(label: "Description") {
            TextField(summaryPrompt, text: $summary, axis: .vertical)
                .lineLimit(3...8)
                .odinTextInput()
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

// MARK: - Edit toggle

/// The toolbar button that switches a page between reading and editing: Edit, then a checkmark.
struct OdinEditToggle: View {
    @Binding var isEditing: Bool
    /// Editing can't end while something required is missing.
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

// MARK: - Width

extension View {
    /// Keeps reading-width content from stretching across a wide screen.
    func odinReadableWidth(_ maxWidth: CGFloat = 760) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}
