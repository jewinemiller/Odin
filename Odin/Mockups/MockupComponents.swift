import SwiftUI

// MARK: - Toolbar

extension View {
    /// Inline serif title plus a trailing edit action, shared by the wiki pages.
    func wikiChrome(title: String) -> some View {
        self
            .odinBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", systemImage: "pencil") {}
                }
            }
    }
}
