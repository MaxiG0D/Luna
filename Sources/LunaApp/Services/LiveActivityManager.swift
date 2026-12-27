import Foundation
import GRDB
import LunaCore
import LunaStorage
import WidgetKit

#if os(iOS)
import UIKit
#endif

public actor LunaSideEffectsCoordinator {
  public static let shared = LunaSideEffectsCoordinator()

  private var observation: AnyDatabaseCancellable?
  private var database: (any DatabaseWriter)?

  public func startObserving(database: any DatabaseWriter) async {
    self.database = database
    if observation == nil {
      observation = SleepRepository.observeChanges(in: database) {
        Task {
          await LunaSideEffectsCoordinator.shared.reconcileNow()
        }
      }
    }
    await reconcileNow(database: database)
  }

  public func reconcileNow(database overrideDB: (any DatabaseWriter)? = nil) async {
    if let overrideDB {
      self.database = overrideDB
    }
    guard let db = self.database else { return }
    guard let snapshot = try? SleepRepository.fetchSnapshot(from: db) else { return }
    WidgetCenter.shared.reloadAllTimelines()
    await SleepWindowNotificationScheduler.reschedule(
      profile: snapshot.baby,
      prediction: snapshot.prediction
    )
    #if os(iOS) && canImport(ActivityKit)
    let isForeground = await MainActor.run {
      UIApplication.shared.applicationState != .background
    }
    await LiveActivityManager.reconcile(
      baby: snapshot.baby,
      prediction: snapshot.prediction,
      allowCreation: isForeground
    )
    #endif
  }
}

#if os(iOS) && canImport(ActivityKit)
public enum LiveActivityManager {
  public static func reconcile(
    baby: BabyProfileData?,
    prediction: SleepWindowPrediction?,
    allowCreation: Bool = true
  ) async {
    await LunaLiveActivityController.shared.reconcile(
      baby: baby,
      prediction: prediction,
      allowCreation: allowCreation
    )
  }

  public static func endAll() async {
    await LunaLiveActivityController.shared.endAll()
  }

  public static func currentStatus() async -> String {
    await LunaLiveActivityController.shared.currentStatus()
  }

  public static func forceRestart(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async -> String {
    await LunaLiveActivityController.shared.forceRestart(baby: baby, prediction: prediction)
  }
}
#endif
