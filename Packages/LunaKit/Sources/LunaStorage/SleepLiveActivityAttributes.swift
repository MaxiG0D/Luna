#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation
import LunaCore
import OSLog

public struct SleepLiveActivityAttributes: ActivityAttributes, Sendable {
  public struct ContentState: Codable, Hashable, Sendable {
    public var isSleeping: Bool
    public var sessionID: UUID?
    /// Active sleep start when sleeping, or `lastWakeDate` anchor when awake.
    public var startDate: Date
    /// Predicted DreamWindow center when awake; `nil` when sleeping.
    public var targetDate: Date?
    public var windowStart: Date?
    public var windowEnd: Date?
    public var label: String
    public var recommendedWakeBy: Date?
    public var estimatedBedtime: Date?
    public var isNight: Bool

    public init(
      isSleeping: Bool = true,
      sessionID: UUID? = nil,
      startDate: Date,
      targetDate: Date? = nil,
      windowStart: Date? = nil,
      windowEnd: Date? = nil,
      label: String,
      recommendedWakeBy: Date? = nil,
      estimatedBedtime: Date? = nil,
      isNight: Bool = false
    ) {
      self.isSleeping = isSleeping
      self.sessionID = sessionID
      self.startDate = startDate
      self.targetDate = targetDate
      self.windowStart = windowStart
      self.windowEnd = windowEnd
      self.label = label
      self.recommendedWakeBy = recommendedWakeBy
      self.estimatedBedtime = estimatedBedtime
      self.isNight = isNight
    }
  }

  public static let showAwakeLiveActivityDefaultsKey = "luna.liveActivity.showAwake"

  public static var showAwakeLiveActivity: Bool {
    let defaults = LunaEnvironment.sharedDefaults
    if defaults.object(forKey: showAwakeLiveActivityDefaultsKey) == nil {
      return true
    }
    return defaults.bool(forKey: showAwakeLiveActivityDefaultsKey)
  }

  public static func makeContent(
    for prediction: SleepWindowPrediction,
    showAwake: Bool = showAwakeLiveActivity
  ) -> ActivityContent<ContentState>? {
    if prediction.isActiveSleep, let active = prediction.activeSession {
      let state = ContentState(
        isSleeping: true,
        sessionID: active.id,
        startDate: active.startDate,
        targetDate: nil,
        windowStart: nil,
        windowEnd: nil,
        label: prediction.label,
        recommendedWakeBy: prediction.recommendedWakeBy,
        estimatedBedtime: active.kind == .nap ? prediction.estimatedBedtime : nil,
        isNight: active.kind == .night
      )
      return ActivityContent(state: state, staleDate: prediction.recommendedWakeBy)
    }

    guard showAwake else { return nil }
    let fallbackAnchor = prediction.windowCenter.addingTimeInterval(-3600)
    let anchor = min(
      prediction.lastWakeDate ?? fallbackAnchor,
      prediction.windowCenter.addingTimeInterval(-60)
    )
    let state = ContentState(
      isSleeping: false,
      sessionID: nil,
      startDate: anchor,
      targetDate: prediction.windowCenter,
      windowStart: prediction.windowStart,
      windowEnd: prediction.windowEnd,
      label: prediction.label,
      recommendedWakeBy: prediction.recommendedWakeBy,
      estimatedBedtime: prediction.kind == .nap ? prediction.estimatedBedtime : nil,
      isNight: prediction.kind == .night
    )
    return ActivityContent(state: state, staleDate: prediction.windowCenter)
  }

  public var babyID: UUID
  public var babyName: String

  public init(babyID: UUID, babyName: String) {
    self.babyID = babyID
    self.babyName = babyName
  }
}

public actor LunaLiveActivityController {
  public static let shared = LunaLiveActivityController()
  private let logger = Logger(subsystem: "com.maxgariepy.luna", category: "LiveActivity")

  public func reconcile(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      logger.debug("Live Activities disabled in system settings")
      return
    }

    guard let baby,
          let prediction,
          let content = SleepLiveActivityAttributes.makeContent(for: prediction) else {
      await endAll()
      return
    }

    let expectedName = baby.name.isEmpty ? "Baby" : baby.name
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }

    if let existing = liveActivities.first(where: {
      $0.attributes.babyID == baby.id && $0.attributes.babyName == expectedName
    }) {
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
      babyID: baby.id,
      babyName: expectedName
    )
    do {
      _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
    } catch {
      logger.error("Failed to request Live Activity: \(error.localizedDescription)")
    }
  }

  public func endAll() async {
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    for activity in liveActivities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}
#endif
