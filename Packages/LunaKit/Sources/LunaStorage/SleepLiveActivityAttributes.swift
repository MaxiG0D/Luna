#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation

public struct SleepLiveActivityAttributes: ActivityAttributes, Sendable {
  public struct ContentState: Codable, Hashable, Sendable {
    public var startDate: Date
    public var label: String
    public var recommendedWakeBy: Date?
    public var isNight: Bool

    public init(
      startDate: Date,
      label: String,
      recommendedWakeBy: Date? = nil,
      isNight: Bool = false
    ) {
      self.startDate = startDate
      self.label = label
      self.recommendedWakeBy = recommendedWakeBy
      self.isNight = isNight
    }
  }

  public var sessionID: UUID
  public var babyID: UUID
  public var babyName: String

  public init(sessionID: UUID, babyID: UUID, babyName: String) {
    self.sessionID = sessionID
    self.babyID = babyID
    self.babyName = babyName
  }
}
#endif
