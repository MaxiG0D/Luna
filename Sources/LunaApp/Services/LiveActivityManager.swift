import Foundation
import LunaCore
import LunaStorage
import os

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

private actor LiveActivityCoordinator {
  static let shared = LiveActivityCoordinator()
  private let logger = Logger(subsystem: "com.maxgariepy.luna", category: "LiveActivity")

  func reconcile(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      logger.debug("Live Activities disabled in system settings")
      return
    }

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

    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }

    if let existing = liveActivities.first(where: { $0.attributes.sessionID == active.id }) {
      let existingID = existing.id
      await existing.update(content)
      for other in liveActivities where other.id != existingID {
        await other.end(nil, dismissalPolicy: .immediate)
      }
      return
    }

    for activity in liveActivities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }

    let attributes = SleepLiveActivityAttributes(
      sessionID: active.id,
      babyID: baby.id,
      babyName: baby.name.isEmpty ? "Baby" : baby.name
    )
    do {
      _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
    } catch {
      logger.error("Failed to request Live Activity: \(error.localizedDescription)")
    }
  }

  func endAll() async {
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    for activity in liveActivities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}

public enum LiveActivityManager {
  public static func reconcile(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async {
    await LiveActivityCoordinator.shared.reconcile(baby: baby, prediction: prediction)
  }

  public static func endAll() async {
    await LiveActivityCoordinator.shared.endAll()
  }
}
#endif
