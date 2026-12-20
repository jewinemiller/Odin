import Foundation
import SwiftData

/// Something that happened at a point on a timeline.
@Model
final class TimelineEvent {
    var id: UUID = UUID()
    var title: String = ""
    var summary: String = ""
    /// Position on the timeline. Years can be negative, for events before a calendar's epoch.
    var year: Int = 0
    /// Optional free-text detail about when, such as "late autumn" or "the third night of the siege".
    var dateDetail: String = ""
    var isTurningPoint: Bool = false
    /// How other events link to this one in their accounts, as `!reference-name`. Unique within the world;
    /// assigned when the event is named (see `EventReferences.commitName`), empty while untitled.
    var referenceName: String = ""
    var createdAt: Date = Date()

    var timeline: Timeline?
    /// The age the event happened in, which gives its year an era.
    var age: TimelineAge?

    /// Links in its Lore, by which end of the link this event is (see `EventLink`). Use `links` for both.
    @Relationship(deleteRule: .cascade, inverse: \EventLink.source)
    var outgoingLinks: [EventLink]? = []
    @Relationship(deleteRule: .cascade, inverse: \EventLink.target)
    var incomingLinks: [EventLink]? = []

    init(title: String = "", year: Int) {
        self.title = title
        self.year = year
    }

    var displayTitle: String {
        title.isEmpty ? "Untitled event" : title
    }

    /// The year in its age's calendar, e.g. "1066 CE".
    var displayYear: String {
        age?.formatYear(year) ?? "Year \(year)"
    }

    /// e.g. "1066 CE · late autumn".
    var displayDate: String {
        dateDetail.isEmpty ? displayYear : "\(displayYear) · \(dateDetail)"
    }
}
