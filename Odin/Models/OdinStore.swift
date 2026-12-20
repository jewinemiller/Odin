import SwiftData

/// Builds the app's single on-device store.
///
/// `cloudKitDatabase: .automatic` syncs to the user's private iCloud database whenever the
/// app is signed with an iCloud container entitlement, and stays local-only when it isn't.
enum OdinStore {
    static let schema = Schema([World.self, Timeline.self, TimelineEvent.self])

    static func makeContainer() -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the Odin store: \(error)")
        }
    }
}
