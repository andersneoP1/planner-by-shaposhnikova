import ActivityKit
import Foundation

// Receive only a Sendable clock snapshot. Activity handles stay on the same executor as ActivityKit updates.
enum LiveFocus {
    static func update(_ clock: FocusClock, canStart: Bool) async throws {
        guard Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool == true else { return }
        let running = Activity<FocusAttributes>.activities
        for activity in running where !clock.active || activity.attributes.phase != clock.phase.rawValue {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard clock.active else { return }
        let state = FocusAttributes.ContentState(end: clock.end, left: clock.remaining(at: .now))
        let content = ActivityContent(state: state, staleDate: clock.end)
        if let activity = running.first(where: { $0.attributes.phase == clock.phase.rawValue }) {
            if activity.content.state.end != clock.end
                || (clock.end == nil && activity.content.state.left != state.left)
            {
                await activity.update(content)
            }
        } else if canStart && ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try Activity<FocusAttributes>.request(
                attributes: FocusAttributes(phase: clock.phase.rawValue),
                content: content, pushType: nil)
        }
    }
}
