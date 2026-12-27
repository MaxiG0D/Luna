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
    public var isTargetReached: Bool
    public var isNightWake: Bool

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
      isNight: Bool = false,
      isTargetReached: Bool = false,
      isNightWake: Bool = false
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
      self.isTargetReached = isTargetReached
      self.isNightWake = isNightWake
    }

    private enum CodingKeys: String, CodingKey {
      case isSleeping
      case sessionID
      case startDate
      case targetDate
      case windowStart
      case windowEnd
      case label
      case recommendedWakeBy
      case estimatedBedtime
      case isNight
      case isTargetReached
      case isNightWake
    }

    public init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      self.isSleeping = try container.decode(Bool.self, forKey: .isSleeping)
      self.sessionID = try container.decodeIfPresent(UUID.self, forKey: .sessionID)
      self.startDate = try container.decode(Date.self, forKey: .startDate)
      self.targetDate = try container.decodeIfPresent(Date.self, forKey: .targetDate)
      self.windowStart = try container.decodeIfPresent(Date.self, forKey: .windowStart)
      self.windowEnd = try container.decodeIfPresent(Date.self, forKey: .windowEnd)
      self.label = try container.decode(String.self, forKey: .label)
      self.recommendedWakeBy = try container.decodeIfPresent(Date.self, forKey: .recommendedWakeBy)
      self.estimatedBedtime = try container.decodeIfPresent(Date.self, forKey: .estimatedBedtime)
      self.isNight = try container.decode(Bool.self, forKey: .isNight)
      self.isTargetReached = try container.decode(Bool.self, forKey: .isTargetReached)
      self.isNightWake = try container.decodeIfPresent(Bool.self, forKey: .isNightWake) ?? false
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
    now: Date = .now,
    showAwake: Bool = showAwakeLiveActivity
  ) -> ActivityContent<ContentState>? {
    if prediction.isActiveSleep, let active = prediction.activeSession {
      let isCapReached = prediction.recommendedWakeBy.map { $0 <= now } ?? false
      let futureStaleDate = prediction.recommendedWakeBy.flatMap { $0 > now ? $0 : nil }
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
        isNight: active.kind == .night,
        isTargetReached: isCapReached
      )
      return ActivityContent(state: state, staleDate: futureStaleDate)
    }

    guard showAwake else { return nil }
    if prediction.isNightWake {
      let wakeDate = prediction.lastWakeDate ?? now
      let expireDate = wakeDate.addingTimeInterval(TimeInterval(SleepWindowEngine.maxNightWakeGapMinutes * 60))
      let state = ContentState(
        isSleeping: false,
        sessionID: nil,
        startDate: wakeDate,
        targetDate: nil,
        windowStart: nil,
        windowEnd: nil,
        label: "Night wake",
        recommendedWakeBy: nil,
        estimatedBedtime: nil,
        isNight: true,
        isTargetReached: false,
        isNightWake: true
      )
      return ActivityContent(state: state, staleDate: expireDate > now ? expireDate : nil)
    }
    let fallbackAnchor = prediction.windowCenter.addingTimeInterval(-3600)
    let anchor = min(
      prediction.lastWakeDate ?? fallbackAnchor,
      prediction.windowCenter.addingTimeInterval(-60)
    )
    let isReached = prediction.windowCenter <= now
    let futureStaleDate = prediction.windowCenter > now ? prediction.windowCenter : nil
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
      isNight: prediction.kind == .night,
      isTargetReached: isReached
    )
    return ActivityContent(state: state, staleDate: futureStaleDate)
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
  private var lastStatus: String = "Not started yet"

  public func currentStatus() -> String {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      return "Disabled in iOS Settings"
    }
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    if let existing = liveActivities.first {
      let state = existing.content.state
      let mode = state.isSleeping ? "Sleeping" : (state.isNightWake ? "Awake" : "Next")
      return "Active · \(mode): \(state.label)"
    }
    return lastStatus
  }

  public func forceRestart(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async -> String {
    await endAll()
    await reconcile(baby: baby, prediction: prediction)
    return currentStatus()
  }

  public func reconcile(
    baby: BabyProfileData?,
    prediction: SleepWindowPrediction?,
    allowCreation: Bool = true
  ) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      lastStatus = "Disabled in iOS Settings"
      logger.notice("Live Activities disabled in system settings")
      return
    }

    guard let baby,
          let prediction,
          let content = SleepLiveActivityAttributes.makeContent(for: prediction) else {
      await endAll()
      lastStatus = prediction == nil ? "Waiting for first sleep entry" : "Hidden (next-sleep off)"
      return
    }

    let expectedName = baby.name.isEmpty ? "Baby" : baby.name
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    let mode = content.state.isSleeping ? "Sleeping" : (content.state.isNightWake ? "Awake" : "Next")

    if let existing = liveActivities.first(where: {
      $0.attributes.babyID == baby.id && ($0.attributes.babyName == expectedName || !allowCreation)
    }) {
      let existingID = existing.id
      await existing.update(content)
      for other in liveActivities where other.id != existingID {
        await other.end(nil, dismissalPolicy: .immediate)
      }
      lastStatus = "Active · \(mode): \(content.state.label)"
      logger.notice("Updated Live Activity (\(mode): \(content.state.label))")
      return
    }

    guard allowCreation else {
      lastStatus = "Waiting for app open (background sync)"
      logger.notice("Skipping new Live Activity request while backgrounded; will start on next foreground open")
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
      lastStatus = "Active · \(mode): \(content.state.label)"
      logger.notice("Requested Live Activity (\(mode): \(content.state.label))")
    } catch {
      logger.error("Initial Live Activity request failed: \(error.localizedDescription)")
      try? await Task.sleep(for: .milliseconds(700))
      do {
        _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
        lastStatus = "Active · \(mode): \(content.state.label)"
        logger.notice("Requested Live Activity on retry (\(mode): \(content.state.label))")
      } catch {
        lastStatus = "Error: \(error.localizedDescription)"
        logger.error("Failed to request Live Activity after retry: \(error.localizedDescription)")
      }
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
