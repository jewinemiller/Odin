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
    var createdAt: Date = Date()

    var timeline: Timeline?

    init(title: String = "", year: Int) {
        self.title = title
        self.year = year
    }

    var displayTitle: String {
        title.isEmpty ? "Untitled event" : title
    }

    /// e.g. "Year 412 · late autumn".
    var displayDate: String {
        dateDetail.isEmpty ? "Year \(year)" : "Year \(year) · \(dateDetail)"
    }
}
