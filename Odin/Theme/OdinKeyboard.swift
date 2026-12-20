import SwiftData
import SwiftUI

// The Done seal: a forest-green checkmark seal pinned to the top-right corner of the field
// being edited. It scrolls with the field, and tapping it puts the keyboard away and saves.
//
// Every text field marks itself with `.odinTextInput()`, which reports its focus up through a
// preference. `OdinField` reads that preference and shows the seal on its box while editing.

extension View {
    /// Marks a text field so the field box around it shows the Done seal while it is being edited.
    /// `onFocusChange` hears when the field starts or stops being edited.
    func odinTextInput(onFocusChange: ((Bool) -> Void)? = nil) -> some View {
        modifier(TextInputFocusModifier(onFocusChange: onFocusChange))
    }

    /// Pins the Done seal to this view's top-right corner while a marked text field inside it is focused.
    func odinDoneSeal() -> some View {
        modifier(DoneSealModifier())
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
    let onFocusChange: ((Bool) -> Void)?
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .preference(key: TextInputFocusKey.self, value: isFocused)
            .onChange(of: isFocused) { _, focused in onFocusChange?(focused) }
    }
}

private struct DoneSealModifier: ViewModifier {
    @State private var isEditing = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if isEditing {
                    DoneSeal()
                        // Centres the seal on the box's top edge, a little in from the right.
                        .offset(x: DoneSeal.hitPadding - 16 + DoneSeal.diameter / 2, y: -(DoneSeal.hitPadding + DoneSeal.diameter / 2))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .onPreferenceChange(TextInputFocusKey.self) { editing in
                withAnimation(.spring(duration: 0.25)) { isEditing = editing }
            }
    }
}

/// A round forest seal with a gold-leaf ring and a vellum checkmark.
private struct DoneSeal: View {
    static let diameter: CGFloat = 26
    /// Extra invisible tap area around the seal.
    static let hitPadding: CGFloat = 8

    @Environment(\.modelContext) private var context

    var body: some View {
        Button(action: finish) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.odinVellum)
                .frame(width: Self.diameter, height: Self.diameter)
                .background(Color.odinForest, in: .circle)
                .overlay(Circle().strokeBorder(Color.odinGoldLeaf, lineWidth: 1.5))
                .shadow(color: Color.odinInk.opacity(0.25), radius: 2, y: 1)
                .padding(Self.hitPadding)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Done")
    }

    /// Puts the keyboard away and writes any pending changes to the store.
    private func finish() {
        dismissKeyboard()
        try? context.save()
    }
}
