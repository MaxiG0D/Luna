import Foundation
import LunaCore
import LunaStorage

#if os(iOS) && canImport(ActivityKit)
public enum LiveActivityManager {
  public static func reconcile(baby: BabyProfileData?, prediction: SleepWindowPrediction?) async {
    await LunaLiveActivityController.shared.reconcile(baby: baby, prediction: prediction)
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
