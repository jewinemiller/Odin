import SwiftUI

/// Creates a timeline: its name and description, and the calendar of its first age.
/// Later ages are added from the timeline itself.
struct TimelineFormSheet: View {
    /// Eras already used in the world, offered for the first age.
    let suggestedEras: [EraStyle]
    var calendars: [WorldCalendar] = []
    let onCreate: (_ name: String, _ summary: String, _ firstAge: AgeDraft) -> Void

    @State private var name = ""
    @State private var summary = ""
    @State private var firstAge = AgeDraft()

    private let firstAgeName = TimelineAge.defaultName(at: 0)

    var body: some View {
        OdinFormSheet(title: "New Timeline", confirmTitle: "Create", canConfirm: !name.trimmed.isEmpty && firstAge.canSave) {
            onCreate(name.trimmed, summary.trimmed, firstAge)
        } content: {
            NameAndSummaryFields(
                name: $name,
                summary: $summary,
                namePrompt: "The Reckoning of the March",
                summaryPrompt: "Whose history this timeline follows"
            )
            OdinSectionHeader(title: "First Age")
            AgeFields(draft: $firstAge, namePrompt: firstAgeName, suggestedEras: suggestedEras, calendars: calendars)
        }
        .presentationDetents([.large])
    }
}
