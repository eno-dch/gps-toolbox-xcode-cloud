import ActivityKit
import Foundation
import ToolboxCore

@MainActor
final class TripLiveActivity {
    private var activity: Activity<TripActivityAttributes>?
    private var pending: Task<Void, Never>?
    private var lastUpdate: Date?

    var isActive: Bool {
        guard let activity else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    init() {
        let interrupted = Activity<TripActivityAttributes>.activities
        pending = Task {
            for activity in interrupted {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func start(_ trip: Trip) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = TripActivityAttributes(
            id: trip.id, title: trip.mode.title, icon: trip.mode.icon, startedAt: trip.startedAt
        )
        activity = try? Activity.request(
            attributes: attributes,
            content: ActivityContent(state: .init(speedKPH: nil, peakKPH: nil), staleDate: nil),
            pushType: nil
        )
        lastUpdate = nil
    }

    func update(fix: Fix, stats: SpeedStats, now: Date) {
        guard let activity, isActive else { return }
        if let lastUpdate, now.timeIntervalSince(lastUpdate) < 5 { return }
        lastUpdate = now
        let state = TripActivityAttributes.ContentState(
            speedKPH: Self.displaySpeed(fix.speed), peakKPH: Self.displaySpeed(stats.topSpeed)
        )
        let content = ActivityContent(state: state, staleDate: fix.timestamp.addingTimeInterval(Fix.freshness))
        let previous = pending
        pending = Task {
            await previous?.value
            await activity.update(content)
        }
    }

    func finish() {
        guard let activity else { return }
        self.activity = nil
        let previous = pending
        pending = Task {
            await previous?.value
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func displaySpeed(_ speed: Double?) -> Int? {
        speed.flatMap { Int(exactly: ($0 * 3.6).rounded()) }
    }
}
