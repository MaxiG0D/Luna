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

  @Test("Formats wake cluster labels for 12-hour and 24-hour locales")
  func formatsWakeClusterLabelsByLocale() {
    let report12 = NightWakeAnalyzer.analyze(
      sessions: [],
      rangeDays: 7,
      endingAt: date(2026, 12, 26, 12, 0),
      calendar: cal,
      locale: Locale(identifier: "en_US")
    )
    let report24 = NightWakeAnalyzer.analyze(
      sessions: [],
      rangeDays: 7,
      endingAt: date(2026, 12, 26, 12, 0),
      calendar: cal,
      locale: Locale(identifier: "fr_CA")
    )

    #expect(report12.hourlyWakeClusters.map(\.id) == ["20-21", "22-23", "00-01", "02-03", "04", "05-06"])
    #expect(report24.hourlyWakeClusters.map(\.id) == ["20-21", "22-23", "00-01", "02-03", "04", "05-06"])
    #expect(report12.hourlyWakeClusters.map(\.label) == ["8–9p", "10–11p", "12–1a", "2–3a", "4a", "5–6a"])
    #expect(report24.hourlyWakeClusters.map(\.label) == ["20–21", "22–23", "00–01", "02–03", "04", "05–06"])
  }

  @Test("Formats compactTime and minutesFromMidnight for 12-hour and 24-hour locales")
  func formatsClockTimesByLocale() {
    let us = Locale(identifier: "en_US")
    let gb = Locale(identifier: "en_GB")
    let ca = Locale(identifier: "fr_CA")
    let midnight = date(2026, 12, 26, 0, 5)
    let afternoon = date(2026, 12, 26, 13, 25)

    #expect(SleepFormatting.uses24HourClock(locale: us) == false)
    #expect(SleepFormatting.uses24HourClock(locale: gb) == true)
    #expect(SleepFormatting.uses24HourClock(locale: ca) == true)

    #expect(SleepFormatting.compactTime(midnight, calendar: cal, locale: us) == "12:05a")
    #expect(SleepFormatting.compactTime(afternoon, calendar: cal, locale: us) == "1:25p")
    #expect(SleepFormatting.compactTime(midnight, calendar: cal, locale: gb) == "00:05")
    #expect(SleepFormatting.compactTime(afternoon, calendar: cal, locale: gb) == "13:25")
    #expect(SleepFormatting.compactTime(midnight, calendar: cal, locale: ca) == "00:05")
    #expect(SleepFormatting.compactTime(afternoon, calendar: cal, locale: ca) == "13:25")

    #expect(SleepFormatting.formatMinutesFromMidnight(5, locale: us) == "12:05 AM")
    #expect(SleepFormatting.formatMinutesFromMidnight(13 * 60 + 25, locale: us) == "1:25 PM")
    #expect(SleepFormatting.formatMinutesFromMidnight(5, locale: gb) == "00:05")
    #expect(SleepFormatting.formatMinutesFromMidnight(13 * 60 + 25, locale: gb) == "13:25")
    #expect(SleepFormatting.formatMinutesFromMidnight(5, locale: ca) == "00:05")
    #expect(SleepFormatting.formatMinutesFromMidnight(13 * 60 + 25, locale: ca) == "13:25")
  }

  @Test("currentNightSummary handles first stretch and excludes prior morning")
  func currentNightSummaryFirstStretch() {
    let babyID = UUID()
    let prevMorning = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 4, 0),
      endDate: date(2026, 12, 26, 7, 0),
      kind: .night
    )
    let nap = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 13, 0),
      endDate: date(2026, 12, 26, 14, 15),
      kind: .nap
    )
    let active = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 21, 6),
      endDate: nil,
      kind: .night
    )
    let now = date(2026, 12, 26, 21, 21)
    let summary = NightWakeAnalyzer.currentNightSummary(
      sessions: [prevMorning, nap, active],
      activeSession: active,
      now: now
    )
    #expect(summary.bedtimeStart == active.startDate)
    #expect(summary.wakeCount == 0)
    #expect(Int(summary.totalAsleepInterval) == 15 * 60)
    #expect(Int(summary.longestStretchInterval) == 15 * 60)
  }

  @Test("currentNightSummary aggregates multi-stretch night across wakes")
  func currentNightSummaryAfterTwoWakes() {
    let babyID = UUID()
    let s1 = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 19, 30),
      endDate: date(2026, 12, 26, 22, 30),
      kind: .night
    )
    let s2 = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 22, 50),
      endDate: date(2026, 12, 27, 0, 20),
      kind: .night
    )
    let active = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 27, 0, 40),
      endDate: nil,
      kind: .night
    )
    let now = date(2026, 12, 27, 1, 10)
    let summary = NightWakeAnalyzer.currentNightSummary(
      sessions: [s1, s2, active],
      activeSession: active,
      now: now
    )
    #expect(summary.bedtimeStart == s1.startDate)
    #expect(summary.wakeCount == 2)
    #expect(Int(summary.totalAsleepInterval) == (180 + 90 + 30) * 60)
    #expect(Int(summary.longestStretchInterval) == 180 * 60)
  }

  @Test("currentNightSummary(lastNightSession:) counts current awake gap as a wake")
  func currentNightSummaryDuringAwakeWake() {
    let babyID = UUID()
    let s1 = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 19, 30),
      endDate: date(2026, 12, 26, 22, 30),
      kind: .night
    )
    let s2 = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 22, 50),
      endDate: date(2026, 12, 27, 0, 20),
      kind: .night
    )
    let afterFirst = NightWakeAnalyzer.currentNightSummary(
      sessions: [s1],
      lastNightSession: s1
    )
    #expect(afterFirst.bedtimeStart == s1.startDate)
    #expect(afterFirst.wakeCount == 1)
    #expect(Int(afterFirst.totalAsleepInterval) == 180 * 60)
    #expect(Int(afterFirst.longestStretchInterval) == 180 * 60)

    let afterSecond = NightWakeAnalyzer.currentNightSummary(
      sessions: [s1, s2],
      lastNightSession: s2
    )
    #expect(afterSecond.bedtimeStart == s1.startDate)
    #expect(afterSecond.wakeCount == 2)
    #expect(Int(afterSecond.totalAsleepInterval) == (180 + 90) * 60)
    #expect(Int(afterSecond.longestStretchInterval) == 180 * 60)
  }
}
