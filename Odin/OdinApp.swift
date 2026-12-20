import SwiftData
import SwiftUI

@main
struct OdinApp: App {
    private let container = OdinStore.makeContainer()

    init() {
        OdinAppearance.apply()
        OdinStore.migrate(container)
    }

    var body: some Scene {
        WindowGroup {
            WorldsView()
                .preferredColorScheme(.light)
                .tint(.odinForest)
        }
        .modelContainer(container)
    }
}
