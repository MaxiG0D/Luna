import Foundation
import LunaCore
import Testing

@Suite("NightWakeAnalyzer Tests")
struct NightWakeAnalyzerTests {
  private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 0)!
    return c
  }()

  private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  @Test("Groups midnight crossings, detects false starts, wakes, clusters, and daytime balance")
  func analyzesNightsAccurately() {
    let babyID = UUID()
    let sessions: [SleepSessionData] = [
      // Day 24 naps (total 3h 45m, short last WW 2h15m) -> rough night (3 wakes, incl false start)
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 24, 9, 0), endDate: date(2026, 12, 24, 10, 30), kind: .nap),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 24, 12, 45), endDate: date(2026, 12, 24, 14, 15), kind: .nap),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 24, 16, 30), endDate: date(2026, 12, 24, 17, 15), kind: .nap),
      // Night 24: bedtime 19:30, false start 20:15..20:30, wake 00:30..00:50, wake 03:30..03:50, morning 07:00
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 24, 19, 30), endDate: date(2026, 12, 24, 20, 15), kind: .night, wakeTags: [.rocked]),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 24, 20, 30), endDate: date(2026, 12, 25, 0, 30), kind: .night, wakeTags: [.fed]),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 0, 50), endDate: date(2026, 12, 25, 3, 30), kind: .night, wakeTags: [.fed]),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 3, 50), endDate: date(2026, 12, 25, 7, 0), kind: .night),

      // Day 25 naps (total 3h 00m, longer last WW 2h45m) -> calmer night (1 wake)
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 9, 0), endDate: date(2026, 12, 25, 10, 15), kind: .nap),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 12, 30), endDate: date(2026, 12, 25, 13, 30), kind: .nap),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 16, 0), endDate: date(2026, 12, 25, 16, 45), kind: .nap),
      // Night 25: bedtime 19:30, longest stretch 6h (19:30..01:30), 1 wake
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 1, 30), kind: .night, wakeTags: [.fed]),
      SleepSessionData(babyID: babyID, startDate: date(2026, 12, 26, 1, 45), endDate: date(2026, 12, 26, 7, 0), kind: .night),
    ]

    let report = NightWakeAnalyzer.analyze(sessions: sessions, rangeDays: 7, endingAt: date(2026, 12, 26, 12, 0), calendar: cal)
    #expect(report.nights.count == 2)
    #expect(report.nights[0].wakeCount == 3)
    #expect(report.nights[0].falseStartCount == 1)
    #expect(report.nights[0].longestStretchMinutes == 240)
    #expect(report.nights[0].finalWakeWindowMinutes == 135)
    #expect(report.nights[1].wakeCount == 1)
    #expect(report.nights[1].longestStretchMinutes == 360)
    #expect(report.nights[1].finalWakeWindowMinutes == 165)

    #expect(report.longestStretchDeltaMinutes == 120)
    #expect(report.wakesDelta == -2.0)
    #expect(report.bestNightsBalance?.averageDaySleepMinutes == 180)
    #expect(report.roughNightsBalance?.averageDaySleepMinutes == 225)
    #expect(report.topWakeTags.first?.tag == .fed)
    #expect(report.topWakeTags.first?.count == 3)

    let midnightBucket = report.hourlyWakeClusters.first(where: { $0.id == "00-01" })
    #expect(midnightBucket?.count == 2)
  }
}
