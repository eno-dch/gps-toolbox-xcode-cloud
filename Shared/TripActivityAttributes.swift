import ActivityKit
import Foundation

struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var speedKPH: Int?
        var peakKPH: Int?
    }

    let id: UUID
    let title: String
    let icon: String
    let startedAt: Date
}
