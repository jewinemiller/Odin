import SwiftUI

/// The design mockups, kept apart from the real app as a visual reference.
/// Reached from the palette button on the home screen.
struct DesignReferenceView: View {
    /// Navigation value for this screen.
    struct Route: Hashable {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Mockups of planned screens, built from the app's theme with sample content. Real features follow these layouts.")
                    .font(.odinBody)
                    .foregroundStyle(Color.odinInkFaded)
                ForEach(MockupPage.allCases) { page in
                    NavigationLink(value: page) { MockupRow(page: page) }
                        .buttonStyle(.plain)
                }
            }
            .padding(OdinMetrics.screenPadding)
            .odinReadableWidth()
        }
        .odinBackground()
        .navigationTitle("Design Reference")
        .navigationBarTitleDisplayMode(.inline)
    }
}
