import Foundation
import LunaCore
import Testing

@Suite("SleepWindowEngine Tests")
struct SleepWindowEngineTests {
  private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 0)!
    return c
  }()

  private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  private func fiveMonthProfile(offset: Int = 0) -> BabyProfileData {
    BabyProfileData(
      id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
      name: "Luna",
      birthDate: date(2026, 7, 12, 12, 0),
      targetNapCount: 3,
      bedtimeMinutesFromMidnight: 19 * 60 + 30,
      capLastNapMinutes: 45,
      sweetSpotOffsetMinutes: offset
    )
  }

  @Test("5-month 3-nap baseline windows match 2h / 2h15 / 2h30 / 2h45")
  func baselineFiveMonths() {
    let base = SleepWindowEngine.baseline(forAgeMonths: 5)
    #expect(base.defaultNapCount == 3)
    #expect(base.wakeWindowMinutes == [120, 135, 150, 165])
    #expect(base.daySleepGoalMinutes == 180...210)
  }

  @Test("Age baseline scales cleanly from 3m to 18m")
  func ageScaling() {
    #expect(SleepWindowEngine.baseline(forAgeMonths: 3).defaultNapCount == 4)
    #expect(SleepWindowEngine.baseline(forAgeMonths: 8).defaultNapCount == 2)
    #expect(SleepWindowEngine.baseline(forAgeMonths: 18).defaultNapCount == 1)
  }

  @Test("Predicts Nap 1 after morning wake using 2h baseline")
  func predictsNap1() {
    let profile = fiveMonthProfile()
    let morning = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 25, 19, 30),
      endDate: date(2026, 12, 26, 7, 0),
      kind: .night
    )
    let pred = SleepWindowEngine.predict(for: profile, sessions: [morning], now: date(2026, 12, 26, 8, 30), calendar: cal)
    #expect(pred != nil)
    #expect(pred?.label == "Nap 1")
    #expect(pred?.predictedWakeWindowMinutes == 120)
    #expect(pred?.windowCenter == date(2026, 12, 26, 9, 0))
    #expect(pred?.windowStart == date(2026, 12, 26, 8, 55))
    #expect(pred?.windowEnd == date(2026, 12, 26, 9, 10))
  }

  @Test("Compresses wake window after short catnap (< 45 min)")
  func shortNapCompression() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 9, 0), endDate: date(2026, 12, 26, 9, 30), kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 10, 30), calendar: cal)
    #expect(pred?.label == "Nap 2")
    #expect(pred?.shortNapAdjustmentMinutes == 9)
    #expect(pred?.predictedWakeWindowMinutes == 135 - 9)
  }

  @Test("Dynamically caps Nap 3 to protect 7:30 PM bedtime and final wake window")
  func nap3CapProtection() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 9, 0), endDate: date(2026, 12, 26, 10, 15), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 12, 30), endDate: date(2026, 12, 26, 14, 0), kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 15, 45), calendar: cal)
    #expect(pred?.label == "Nap 3")
    // Window center = 14:00 + 150m = 16:30. Bedtime latest = 20:00. Final WW = 165m -> max nap end 17:15 -> 45m cap.
    #expect(pred?.recommendedNapCapMinutes == 45)
    #expect(pred?.recommendedWakeBy == date(2026, 12, 26, 17, 15))
  }

  @Test("Blends 10-day rolling personal median and applies manual offset")
  func personalBlendingAndOffset() {
    let profile = fiveMonthProfile(offset: 10)
    var sessions: [SleepSessionData] = []
    for day in 18...25 {
      // Morning wake 07:00, Nap 1 at 09:20 (140m WW -> +20m over 120m baseline)
      sessions.append(SleepSessionData(babyID: profile.id, startDate: date(2026, 12, day - 1, 19, 30), endDate: date(2026, 12, day, 7, 0), kind: .night))
      sessions.append(SleepSessionData(babyID: profile.id, startDate: date(2026, 12, day, 9, 20), endDate: date(2026, 12, day, 10, 20), kind: .nap))
    }
    sessions.append(SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night))

    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 8, 0), calendar: cal)
    #expect(pred != nil)
    #expect((pred?.usedPersonalSamples ?? 0) >= 3)
    // 0.6 * 140 + 0.4 * 120 = 132, plus +10 offset = 142
    #expect(pred?.predictedWakeWindowMinutes == 142)
  }

  @Test("Active final nap returns recommended wake-by cap time")
  func activeFinalNapCap() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 9, 0), endDate: date(2026, 12, 26, 10, 15), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 12, 30), endDate: date(2026, 12, 26, 13, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 16, 15), endDate: nil, kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 16, 30), calendar: cal)
    #expect(pred?.isActiveSleep == true)
    #expect(pred?.label == "Nap 3")
    #expect(pred?.recommendedWakeBy == date(2026, 12, 26, 17, 0))
  }

  @Test("Expands Nap 3 cap when earlier day sleep is well below goal")
  func lowDaySleepExpandsNap3Cap() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      // Nap 1: 40m
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 7, 30), endDate: date(2026, 12, 26, 8, 10), kind: .nap),
      // Nap 2: 33m (total prior = 73m vs 180m min goal -> shortfall = 107m)
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 10, 30), endDate: date(2026, 12, 26, 11, 3), kind: .nap),
      // Active Nap 3 starting early at 13:34
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 13, 34), endDate: nil, kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 13, 45), calendar: cal)
    #expect(pred?.label == "Nap 3")
    #expect(pred?.recommendedNapCapMinutes == 107)
    #expect(pred?.recommendedWakeBy == date(2026, 12, 26, 15, 21))
  }

  @Test("Bedtime ceiling still overrides low-day-sleep catch-up when Nap 3 starts late")
  func bedtimeStillOverridesCatchUpCap() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      // Total prior = 73m vs 180m min goal -> shortfall = 107m
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 7, 30), endDate: date(2026, 12, 26, 8, 10), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 10, 30), endDate: date(2026, 12, 26, 11, 3), kind: .nap),
      // Active Nap 3 starting late at 16:40; bedtime latest 20:00 - 165m final WW = 17:15 -> 35m ceiling
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 16, 40), endDate: nil, kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 16, 45), calendar: cal)
    #expect(pred?.label == "Nap 3")
    #expect(pred?.recommendedNapCapMinutes == 35)
    #expect(pred?.recommendedWakeBy == date(2026, 12, 26, 17, 15))
  }

  @Test("Active Nap 2 projects Nap 3 with cap and Bedtime")
  func activeNap2ProjectsRemainingSlots() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 9, 0), endDate: date(2026, 12, 26, 10, 15), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 12, 30), endDate: nil, kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 12, 50), calendar: cal)
    #expect(pred?.isActiveSleep == true)
    #expect(pred?.label == "Nap 2")
    #expect(pred?.upcomingSlots.map(\.label) == ["Nap 3", "Bedtime"])
    #expect(pred?.upcomingSlots.first?.suggestedCapMinutes != nil)
    #expect(pred?.estimatedBedtime != nil)
    #expect(pred?.estimatedBedtime == pred?.upcomingSlots.last?.targetTime)
  }

  @Test("Active Nap 3 projects Bedtime after wake-by; active Night has no upcoming slots")
  func activeNap3AndNightProjections() {
    let profile = fiveMonthProfile()
    let nap3Sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 9, 0), endDate: date(2026, 12, 26, 10, 15), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 12, 30), endDate: date(2026, 12, 26, 13, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 16, 15), endDate: nil, kind: .nap),
    ]
    let nap3Pred = SleepWindowEngine.predict(for: profile, sessions: nap3Sessions, now: date(2026, 12, 26, 16, 30), calendar: cal)
    // Wake by = 17:00, final WW = 165m -> Bedtime at 19:45
    #expect(nap3Pred?.recommendedWakeBy == date(2026, 12, 26, 17, 0))
    #expect(nap3Pred?.upcomingSlots.map(\.label) == ["Bedtime"])
    #expect(nap3Pred?.estimatedBedtime == date(2026, 12, 26, 19, 45))

    let nightSessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 19, 35), endDate: nil, kind: .night),
    ]
    let nightPred = SleepWindowEngine.predict(for: profile, sessions: nightSessions, now: date(2026, 12, 26, 20, 0), calendar: cal)
    #expect(nightPred?.isActiveSleep == true)
    #expect(nightPred?.kind == .night)
    #expect(nightPred?.upcomingSlots.isEmpty == true)
    #expect(nightPred?.estimatedBedtime == nil)
  }

  @Test("Failed micro-nap (< 20m) does not consume a nap slot but still trims next WW")
  func failedMicroNapDoesNotConsumeSlot() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 7, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 7, 30), endDate: date(2026, 12, 26, 8, 30), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 11, 15), endDate: date(2026, 12, 26, 11, 30), kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 12, 0), calendar: cal)
    #expect(pred?.completedNapsToday == 1)
    #expect(pred?.todayDaySleepMinutes == 75)
    #expect(pred?.label == "Nap 2")
    #expect(pred?.shortNapAdjustmentMinutes == 18)
    #expect(pred?.windowCenter == date(2026, 12, 26, 13, 27))
  }

  @Test("Early wake after final nap triggers bridge nap instead of early bedtime")
  func earlyThirdNapWakeTriggersBridgeNapInsteadOfEarlyBedtime() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 6, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 7, 30), endDate: date(2026, 12, 26, 8, 30), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 10, 45), endDate: date(2026, 12, 26, 11, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 14, 0), endDate: date(2026, 12, 26, 14, 45), kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 15, 0), calendar: cal)
    #expect(pred?.label == "Nap 4")
    #expect(pred?.kind == .nap)
    #expect(pred?.windowCenter == date(2026, 12, 26, 17, 15))
    #expect(pred?.recommendedNapCapMinutes == 25)
    #expect(pred?.upcomingSlots.last?.label == "Bedtime")
  }

  @Test("Candidate bedtime within 75m of target does not add a bridge nap")
  func reasonableEarlyBedtimeDoesNotAddBridgeNap() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 6, 30), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 8, 30), endDate: date(2026, 12, 26, 9, 30), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 11, 45), endDate: date(2026, 12, 26, 12, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 15, 0), endDate: date(2026, 12, 26, 15, 45), kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 16, 0), calendar: cal)
    #expect(pred?.label == "Bedtime")
    #expect(pred?.kind == .night)
    #expect(pred?.windowCenter == date(2026, 12, 26, 18, 30))
  }

  @Test("Active bridge nap projects wake-by cap and Bedtime")
  func activeBridgeNapProjectsBedtimeAndWakeBy() {
    let profile = fiveMonthProfile()
    let sessions = [
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 25, 19, 30), endDate: date(2026, 12, 26, 6, 0), kind: .night),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 7, 30), endDate: date(2026, 12, 26, 8, 30), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 10, 45), endDate: date(2026, 12, 26, 11, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 14, 0), endDate: date(2026, 12, 26, 14, 45), kind: .nap),
      SleepSessionData(babyID: profile.id, startDate: date(2026, 12, 26, 17, 15), endDate: nil, kind: .nap),
    ]
    let pred = SleepWindowEngine.predict(for: profile, sessions: sessions, now: date(2026, 12, 26, 17, 20), calendar: cal)
    #expect(pred?.isActiveSleep == true)
    #expect(pred?.label == "Nap 4")
    #expect(pred?.recommendedWakeBy == date(2026, 12, 26, 17, 40))
    #expect(pred?.upcomingSlots.map(\.label) == ["Bedtime"])
    #expect(pred?.estimatedBedtime != nil)
  }

  @Test("Evening false start / post-bedtime wake returns night wake mode")
  func eveningNightWakeMode() {
    let profile = fiveMonthProfile()
    let stretch = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 26, 21, 6),
      endDate: date(2026, 12, 26, 22, 10),
      kind: .night
    )
    let pred = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 26, 22, 15),
      calendar: cal
    )
    #expect(pred?.isNightWake == true)
    #expect(pred?.isActiveSleep == false)
    #expect(pred?.kind == .night)
    #expect(pred?.label == "Night")
    #expect(pred?.upcomingSlots.isEmpty == true)
    #expect(pred?.estimatedBedtime == nil)
    #expect(pred?.lastWakeDate == date(2026, 12, 26, 22, 10))
    #expect(pred?.awakeMinutes == 5)
    #expect(pred?.lastCompletedSession == stretch)
  }

  @Test("Overnight wake after midnight stays in night wake mode without Nap 1")
  func overnightAfterMidnightWakeMode() {
    let profile = fiveMonthProfile()
    let stretch = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 26, 21, 6),
      endDate: date(2026, 12, 27, 2, 20),
      kind: .night
    )
    let pred = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 27, 2, 35),
      calendar: cal
    )
    #expect(pred?.isNightWake == true)
    #expect(pred?.kind == .night)
    #expect(pred?.upcomingSlots.isEmpty == true)
    #expect(pred?.estimatedBedtime == nil)
    #expect(pred?.awakeMinutes == 15)
  }

  @Test("Early wake at 6:45 stays night wake until 7:30 morning cutoff")
  func earlyWakeTransitionsAtSevenThirty() {
    let profile = fiveMonthProfile()
    let stretch = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 26, 21, 0),
      endDate: date(2026, 12, 27, 6, 45),
      kind: .night
    )
    let beforeCutoff = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 27, 7, 15),
      calendar: cal
    )
    #expect(beforeCutoff?.isNightWake == true)
    #expect(beforeCutoff?.upcomingSlots.isEmpty == true)

    let afterCutoff = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 27, 7, 35),
      calendar: cal
    )
    #expect(afterCutoff?.isNightWake == false)
    #expect(afterCutoff?.label == "Nap 1")
  }

  @Test("Morning wake at 7:35 predicts Nap 1 immediately")
  func morningWakePredictsNap1() {
    let profile = fiveMonthProfile()
    let stretch = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 26, 20, 0),
      endDate: date(2026, 12, 27, 7, 35),
      kind: .night
    )
    let pred = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 27, 7, 50),
      calendar: cal
    )
    #expect(pred?.isNightWake == false)
    #expect(pred?.label == "Nap 1")
  }

  @Test("Stale night wake over 3 hours exits night wake mode")
  func staleNightWakeExitsNightWakeMode() {
    let profile = fiveMonthProfile()
    let stretch = SleepSessionData(
      babyID: profile.id,
      startDate: date(2026, 12, 26, 19, 30),
      endDate: date(2026, 12, 26, 21, 30),
      kind: .night
    )
    let pred = SleepWindowEngine.predict(
      for: profile,
      sessions: [stretch],
      now: date(2026, 12, 27, 1, 0),
      calendar: cal
    )
    #expect(pred?.isNightWake == false)
  }
}
