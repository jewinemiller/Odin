import SwiftUI

@main
struct OdinApp: App {
    init() {
        OdinAppearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
                .tint(.odinForest)
        }
    }
}
