import Foundation
import LunaCore
import LunaStorage
import WidgetKit

struct LunaWidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: LunaSnapshot
}

struct LunaTimelineProvider: TimelineProvider {
  func placeholder(in context: Context) -> LunaWidgetEntry {
    let baby = BabyProfileData(name: "Baby", birthDate: Calendar.current.date(byAdding: .month, value: -5, to: .now) ?? .now)
    let pred = SleepWindowPrediction(
      isActiveSleep: false,
      activeSession: nil,
      label: "Nap 3",
      kind: .nap,
      targetNapCount: 3,
      completedNapsToday: 2,
      lastWakeDate: Date().addingTimeInterval(-127 * 60),
      awakeMinutes: 127,
      predictedWakeWindowMinutes: 145,
      windowCenter: Date().addingTimeInterval(18 * 60),
      windowStart: Date().addingTimeInterval(13 * 60),
      windowEnd: Date().addingTimeInterval(28 * 60),
      recommendedWakeBy: Date().addingTimeInterval(63 * 60),
      recommendedNapCapMinutes: 45,
      estimatedBedtime: Date().addingTimeInterval(228 * 60),
      todayDaySleepMinutes: 137,
      daySleepGoalMinutes: 180...210,
      shortNapAdjustmentMinutes: 0,
      usedPersonalSamples: 7,
      baselineWakeWindowsMinutes: [120, 135, 150, 165],
      upcomingSlots: []
    )
    return LunaWidgetEntry(
      date: .now,
      snapshot: LunaSnapshot(baby: baby, activeSession: nil, prediction: pred, recentReport: nil)
    )
  }

  func getSnapshot(in context: Context, completion: @escaping (LunaWidgetEntry) -> Void) {
    if context.isPreview {
      completion(placeholder(in: context))
      return
    }
    completion(loadEntry(at: .now))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<LunaWidgetEntry>) -> Void) {
    let now = Date()
    let entry = loadEntry(at: now)
    let nextUpdate = Calendar.current.date(byAdding: .minute, value: 10, to: now) ?? now.addingTimeInterval(600)
    completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
  }

  private func loadEntry(at date: Date) -> LunaWidgetEntry {
    do {
      let reader = try LunaDatabase.makeReadOnlyReader()
      let snapshot = try SleepRepository.fetchSnapshot(from: reader, now: date)
      return LunaWidgetEntry(date: date, snapshot: snapshot)
    } catch {
      return LunaWidgetEntry(
        date: date,
        snapshot: LunaSnapshot(baby: nil, activeSession: nil, prediction: nil, recentReport: nil)
      )
    }
  }
}
