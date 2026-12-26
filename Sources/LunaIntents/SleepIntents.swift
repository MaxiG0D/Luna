import AppIntents
import Foundation
import LunaCore
import LunaStorage
import OSLog
import SQLiteData
import WidgetKit

#if os(iOS) && canImport(ActivityKit)
import ActivityKit
#endif

private let intentsLogger = Logger(subsystem: "com.maxgariepy.luna", category: "Intents")

private func makeIntentSyncController() throws -> LunaSyncController {
  let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
  return try LunaRuntime.sharedSyncController(inMemory: false, enableCloudSync: !isExtension)
}

private func flushCloudChangesBriefly(_ syncEngine: SyncEngine?) async {
  guard let syncEngine else { return }
  await withTaskGroup(of: Void.self) { group in
    group.addTask {
      do {
        try await syncEngine.sendChanges()
      } catch {
        intentsLogger.warning("Cloud sync flush failed after intent: \(error.localizedDescription)")
      }
    }
    group.addTask {
      try? await Task.sleep(for: .seconds(2))
    }
    await group.next()
    group.cancelAll()
  }
}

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
    let controller = try makeIntentSyncController()
    let db = controller.database
    guard let baby = try SleepRepository.fetchPrimaryBaby(from: db) else {
      return .result()
    }
    let kind: SleepKind = isNight ? .night : .nap
    do {
      _ = try SleepRepository.startSleep(babyID: baby.id, kind: kind, in: db)
    } catch {
      intentsLogger.error("StartSleepIntent failed: \(error.localizedDescription)")
      throw error
    }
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

    await flushCloudChangesBriefly(controller.syncEngine)
    return .result()
  }
}

public struct EndSleepIntent: AppIntent {
  public static let title: LocalizedStringResource = "End Baby Sleep"
  public static let description = IntentDescription("Ends the active sleep session in Luna.")

  @Parameter(title: "Session ID")
  public var sessionID: String?

  public init() {
    self.sessionID = nil
  }

  public init(sessionID: String?) {
    self.sessionID = sessionID
  }

  public func perform() async throws -> some IntentResult {
    let controller = try makeIntentSyncController()
    let db = controller.database
    let targetSessionID = sessionID.flatMap(UUID.init(uuidString:))

    let resolvedBabyID: UUID?
    if let targetSessionID {
      if let ownerID = try SleepRepository.fetchBabyID(forSessionID: targetSessionID, from: db) {
        resolvedBabyID = ownerID
      } else {
        resolvedBabyID = try SleepRepository.fetchPrimaryBaby(from: db)?.id
      }
    } else {
      resolvedBabyID = try SleepRepository.fetchPrimaryBaby(from: db)?.id
    }

    guard let babyID = resolvedBabyID else {
      return .result()
    }

    do {
      _ = try SleepRepository.endActiveSleep(
        babyID: babyID,
        sessionID: targetSessionID,
        at: .now,
        in: db
      )
    } catch {
      intentsLogger.error("EndSleepIntent failed: \(error.localizedDescription)")
      throw error
    }

    #if os(iOS) && canImport(ActivityKit)
    let liveActivities = Activity<SleepLiveActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    for activity in liveActivities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    #endif

    WidgetCenter.shared.reloadAllTimelines()
    await flushCloudChangesBriefly(controller.syncEngine)
    return .result()
  }
}

#if os(iOS)
@available(iOS 17.0, *)
extension StartSleepIntent: LiveActivityIntent {}

@available(iOS 17.0, *)
extension EndSleepIntent: LiveActivityIntent {}
#endif
