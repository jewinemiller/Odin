import SwiftData

/// Builds the app's single on-device store.
///
/// `cloudKitDatabase: .automatic` syncs to the user's private iCloud database whenever the
/// app is signed with an iCloud container entitlement, and stays local-only when it isn't.
enum OdinStore {
    static let schema = Schema([World.self, Timeline.self, TimelineAge.self, TimelineEvent.self, EventLink.self, Entity.self, Tie.self, WorldCalendar.self, CalendarUnit.self, WorldMap.self])

    static func makeContainer() -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the Odin store: \(error)")
        }
    }

    /// Brings data saved by earlier versions up to the current model. Safe to run on every launch.
    @MainActor
    static func migrate(_ container: ModelContainer) {
        let context = container.mainContext
        let timelines = (try? context.fetch(FetchDescriptor<Timeline>())) ?? []
        timelines.forEach { $0.ensureAges(in: context) }
        let worlds = (try? context.fetch(FetchDescriptor<World>())) ?? []
        worlds.forEach { $0.assignMissingReferenceNames() }
        let entities = (try? context.fetch(FetchDescriptor<Entity>())) ?? []
        entities.forEach { $0.foldRetiredDetails() }
        entities.forEach { $0.linkLocationFields(in: context) }
        let ties = (try? context.fetch(FetchDescriptor<Tie>())) ?? []
        ties.forEach { $0.convertRetiredKind() }
        ties.forEach { $0.splitIntoOneWay(in: context) }
        try? context.save()
    }
}
