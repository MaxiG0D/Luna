import Foundation
import LunaCore
import UserNotifications

public enum SleepWindowNotificationScheduler {
  private static let nextWindowID = "com.maxgariepy.luna.nextSleepWindow"
  private static let wakeCapID = "com.maxgariepy.luna.wakeCap"

  public static func requestAuthorization() async -> Bool {
    let center = UNUserNotificationCenter.current()
    do {
      return try await center.requestAuthorization(options: [.alert, .sound])
    } catch {
      return false
    }
  }

  public static func reschedule(profile: BabyProfileData?, prediction: SleepWindowPrediction?, now: Date = .now) async {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [nextWindowID, wakeCapID])

    guard let profile, let prediction else { return }

    let settings = await center.notificationSettings()
    guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
      return
    }

    if prediction.isActiveSleep {
      if let wakeBy = prediction.recommendedWakeBy, wakeBy > now {
        let content = UNMutableNotificationContent()
        content.title = "Wake time for \(prediction.label)"
        content.body = "Waking now helps protect tonight's bedtime and final wake window."
        content.sound = .default

        let delay = max(1, wakeBy.timeIntervalSince(now))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let req = UNNotificationRequest(identifier: wakeCapID, content: content, trigger: trigger)
        try? await center.add(req)
      }
      return
    }

    if prediction.isNightWake {
      return
    }

    let lead = profile.reminderLeadMinutes
    guard lead > 0 else { return }

    let fireDate = prediction.windowStart.addingTimeInterval(TimeInterval(-lead * 60))
    guard fireDate > now else { return }

    let content = UNMutableNotificationContent()
    content.title = "\(prediction.label) DreamWindow in \(lead) min"
    let startStr = SleepFormatting.shortTime(prediction.windowStart)
    let endStr = SleepFormatting.shortTime(prediction.windowEnd)
    if let cap = prediction.recommendedNapCapMinutes {
      content.body = "Window \(startStr) – \(endStr). Suggested cap: \(cap)m to protect bedtime."
    } else {
      content.body = "Ideal window \(startStr) – \(endStr)."
    }
    content.sound = .default

    let delay = max(1, fireDate.timeIntervalSince(now))
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
    let req = UNNotificationRequest(identifier: nextWindowID, content: content, trigger: trigger)
    try? await center.add(req)
  }
}
