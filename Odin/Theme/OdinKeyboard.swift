import SwiftUI

// The keyboard's Done bar: a full-width vellum strip with a gold rule, resting on top of the
// keyboard while one of the screen's text fields is being edited.
//
// Every text field marks itself with `.odinTextInput()`, and every editing screen adds
// `.odinKeyboardBar()` once, at its root. Fields report focus up to their screen through a
// preference, so a screen behind a sheet never shows a bar for the sheet's keyboard.

extension View {
    /// Marks a text field so its screen's keyboard bar appears while the field is being edited.
    func odinTextInput() -> some View {
        modifier(TextInputFocusModifier())
    }

    /// Shows the Done bar above the keyboard while any marked field on this screen is being edited.
    /// Apply once, at the root of the screen (outside its scroll view).
    func odinKeyboardBar() -> some View {
        modifier(KeyboardBarModifier())
    }
}

/// Ends editing in whichever text field has focus.
@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// True when any marked text field beneath the view is focused.
private struct TextInputFocusKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct TextInputFocusModifier: ViewModifier {
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .preference(key: TextInputFocusKey.self, value: isFocused)
    }
}

private struct KeyboardBarModifier: ViewModifier {
    @State private var isEditing = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isEditing {
                    KeyboardDoneBar()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onPreferenceChange(TextInputFocusKey.self) { editing in
                withAnimation(.easeOut(duration: 0.2)) { isEditing = editing }
            }
    }
}

private struct KeyboardDoneBar: View {
    var body: some View {
        HStack {
            Spacer()
            Button(action: dismissKeyboard) {
                Text("Done")
                    .odinEngraved(.odinLabel, tracking: 2)
                    .foregroundStyle(Color.odinForest)
                    .padding(.horizontal, OdinMetrics.screenPadding)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .background(Color.odinVellum)
        .overlay(alignment: .top) { goldRule }
    }

    /// The card border's double gold rule, laid flat along the top edge.
    private var goldRule: some View {
        VStack(spacing: 2) {
            Rectangle().fill(Color.odinGold.opacity(0.7)).frame(height: 1)
            Rectangle().fill(Color.odinGold.opacity(0.35)).frame(height: 0.5)
        }
    }
}
