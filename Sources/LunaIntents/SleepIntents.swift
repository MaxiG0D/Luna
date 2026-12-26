import AppIntents
import Foundation
import LunaCore
import LunaStorage
import WidgetKit

#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

public struct StartSleepIntent: AppIntent {
  public static let title: LocalizedStringResource = "Start Baby Sleep"
  public static let description = IntentDescription("Starts a nap or night sleep session in Luna.")

  @Parameter(title: "Night sleep")
  public var isNight: Bool

  public init() {
    self.isNight = false
  }

  public init(isNight: Bool) {
    self.isNight = isNight
  }

  public func perform() async throws -> some IntentResult {
    let db = try LunaDatabase.makeDatabase(inMemory: false, attachMetadata: true)
    guard let baby = try SleepRepository.fetchPrimaryBaby(from: db) else {
      return .result()
    }
    let kind: SleepKind = isNight ? .night : .nap
    _ = try SleepRepository.startSleep(babyID: baby.id, kind: kind, in: db)
    WidgetCenter.shared.reloadAllTimelines()

    #if os(iOS) && canImport(ActivityKit)
    if ActivityAuthorizationInfo().areActivitiesEnabled,
       let snapshot = try? SleepRepository.fetchSnapshot(from: db),
       let prediction = snapshot.prediction,
       let active = prediction.activeSession {
      let attributes = SleepLiveActivityAttributes(
        sessionID: active.id,
        babyID: baby.id,
        babyName: baby.name.isEmpty ? "Baby" : baby.name
      )
      let state = SleepLiveActivityAttributes.ContentState(
        startDate: active.startDate,
        label: prediction.label,
        recommendedWakeBy: prediction.recommendedWakeBy,
        isNight: active.kind == .night
      )
      _ = try? Activity.request(
        attributes: attributes,
        content: ActivityContent(state: state, staleDate: nil),
        pushType: nil
      )
    }
    #endif

    return .result()
  }
}

public struct EndSleepIntent: AppIntent {
  public static let title: LocalizedStringResource = "End Baby Sleep"
  public static let description = IntentDescription("Ends the active sleep session in Luna.")

  public init() {}

  public func perform() async throws -> some IntentResult {
    let db = try LunaDatabase.makeDatabase(inMemory: false, attachMetadata: true)
    guard let baby = try SleepRepository.fetchPrimaryBaby(from: db) else {
      return .result()
    }
    _ = try SleepRepository.endActiveSleep(babyID: baby.id, in: db)
    WidgetCenter.shared.reloadAllTimelines()

    #if os(iOS) && canImport(ActivityKit)
    for activity in Activity<SleepLiveActivityAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    #endif

    return .result()
  }
}

#if os(iOS)
@available(iOS 17.0, *)
extension StartSleepIntent: LiveActivityIntent {}

@available(iOS 17.0, *)
extension EndSleepIntent: LiveActivityIntent {}
#endif
