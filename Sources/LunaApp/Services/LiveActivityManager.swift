import Foundation
import LunaCore
import LunaStorage

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

public enum LiveActivityManager {
  public static func reconcile(baby: BabyProfileData?, prediction: SweetSpotPrediction?) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

    guard let baby, let prediction, prediction.isActiveSleep, let active = prediction.activeSession else {
      await endAll()
      return
    }

    let state = SleepLiveActivityAttributes.ContentState(
      startDate: active.startDate,
      label: prediction.label,
      recommendedWakeBy: prediction.recommendedWakeBy,
      isNight: active.kind == .night
    )
    let content = ActivityContent(state: state, staleDate: nil)

    let currentActivities = Activity<SleepLiveActivityAttributes>.activities
    if let existing = currentActivities.first(where: { $0.attributes.sessionID == active.id }) {
      let existingID = existing.id
      await existing.update(content)
      for other in Activity<SleepLiveActivityAttributes>.activities where other.id != existingID {
        await other.end(nil, dismissalPolicy: .immediate)
      }
      return
    }

    await endAll()

    let attributes = SleepLiveActivityAttributes(
      sessionID: active.id,
      babyID: baby.id,
      babyName: baby.name.isEmpty ? "Baby" : baby.name
    )
    _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
  }

  public static func endAll() async {
    for activity in Activity<SleepLiveActivityAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}
#endif
