import SwiftUI
import UIKit

/// Applies the Odin look to UIKit-backed chrome that SwiftUI modifiers can't fully reach.
enum OdinAppearance {
    @MainActor
    static func apply() {
        applyNavigationBar()
    }

    @MainActor
    private static func applyNavigationBar() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.titleTextAttributes = [
            .font: OdinUIFont.serif(.headline, weight: .semibold),
            .foregroundColor: UIColor(Color.odinInk),
        ]
        appearance.largeTitleTextAttributes = [
            .font: OdinUIFont.serif(.largeTitle, weight: .semibold),
            .foregroundColor: UIColor(Color.odinInk),
        ]
        let bar = UINavigationBar.appearance()
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance
        bar.compactAppearance = appearance
        bar.tintColor = UIColor(Color.odinForest)
    }
}
