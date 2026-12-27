import Foundation

public struct AgeSleepBaseline: Sendable, Equatable {
  public let defaultNapCount: Int
  /// Wake windows in minutes; length == `defaultNapCount + 1`.
  public let wakeWindowMinutes: [Int]
  public let daySleepGoalMinutes: ClosedRange<Int>

  public init(defaultNapCount: Int, wakeWindowMinutes: [Int], daySleepGoalMinutes: ClosedRange<Int>) {
    self.defaultNapCount = defaultNapCount
    self.wakeWindowMinutes = wakeWindowMinutes
    self.daySleepGoalMinutes = daySleepGoalMinutes
  }
}

public struct UpcomingSleepSlot: Identifiable, Sendable, Equatable {
  public let id: String
  public let label: String
  public let kind: SleepKind
  public let targetTime: Date
  public let suggestedCapMinutes: Int?

  public init(id: String, label: String, kind: SleepKind, targetTime: Date, suggestedCapMinutes: Int?) {
    self.id = id
    self.label = label
    self.kind = kind
    self.targetTime = targetTime
    self.suggestedCapMinutes = suggestedCapMinutes
  }
}

public struct SleepWindowPrediction: Sendable, Equatable {
  public let isActiveSleep: Bool
  public let activeSession: SleepSessionData?
  /// Label for active sleep (e.g. `"Nap 3"`, `"Night"`) or next predicted slot (e.g. `"Nap 3"`, `"Bedtime"`).
  public let label: String
  public let kind: SleepKind
  public let targetNapCount: Int
  public let completedNapsToday: Int
  public let lastWakeDate: Date?
  public let awakeMinutes: Int
  public let predictedWakeWindowMinutes: Int
  public let windowCenter: Date
  public let windowStart: Date
  public let windowEnd: Date
  /// For an active or upcoming final nap, the recommended wake-by time to protect bedtime.
  public let recommendedWakeBy: Date?
  public let recommendedNapCapMinutes: Int?
  public let estimatedBedtime: Date?
  public let todayDaySleepMinutes: Int
  public let daySleepGoalMinutes: ClosedRange<Int>
  public let shortNapAdjustmentMinutes: Int
  public let usedPersonalSamples: Int
  public let baselineWakeWindowsMinutes: [Int]
  public let upcomingSlots: [UpcomingSleepSlot]
  public let isNightWake: Bool
  public let lastCompletedSession: SleepSessionData?

  public init(
    isActiveSleep: Bool,
    activeSession: SleepSessionData?,
    label: String,
    kind: SleepKind,
    targetNapCount: Int,
    completedNapsToday: Int,
    lastWakeDate: Date?,
    awakeMinutes: Int,
    predictedWakeWindowMinutes: Int,
    windowCenter: Date,
    windowStart: Date,
    windowEnd: Date,
    recommendedWakeBy: Date?,
    recommendedNapCapMinutes: Int?,
    estimatedBedtime: Date?,
    todayDaySleepMinutes: Int,
    daySleepGoalMinutes: ClosedRange<Int>,
    shortNapAdjustmentMinutes: Int,
    usedPersonalSamples: Int,
    baselineWakeWindowsMinutes: [Int],
    upcomingSlots: [UpcomingSleepSlot],
    isNightWake: Bool = false,
    lastCompletedSession: SleepSessionData? = nil
  ) {
    self.isActiveSleep = isActiveSleep
    self.activeSession = activeSession
    self.label = label
    self.kind = kind
    self.targetNapCount = targetNapCount
    self.completedNapsToday = completedNapsToday
    self.lastWakeDate = lastWakeDate
    self.awakeMinutes = awakeMinutes
    self.predictedWakeWindowMinutes = predictedWakeWindowMinutes
    self.windowCenter = windowCenter
    self.windowStart = windowStart
    self.windowEnd = windowEnd
    self.recommendedWakeBy = recommendedWakeBy
    self.recommendedNapCapMinutes = recommendedNapCapMinutes
    self.estimatedBedtime = estimatedBedtime
    self.todayDaySleepMinutes = todayDaySleepMinutes
    self.daySleepGoalMinutes = daySleepGoalMinutes
    self.shortNapAdjustmentMinutes = shortNapAdjustmentMinutes
    self.usedPersonalSamples = usedPersonalSamples
    self.baselineWakeWindowsMinutes = baselineWakeWindowsMinutes
    self.upcomingSlots = upcomingSlots
    self.isNightWake = isNightWake
    self.lastCompletedSession = lastCompletedSession
  }

  public func minutesUntilWindow(asOf now: Date) -> Int {
    Int(round(windowStart.timeIntervalSince(now) / 60))
  }

  public func minutesUntilCenter(asOf now: Date) -> Int {
    Int(round(windowCenter.timeIntervalSince(now) / 60))
  }

  /// Normalized progress `0...1.25` from `lastWakeDate` through `windowEnd`.
  public func progress(asOf now: Date) -> Double {
    guard let lastWakeDate else { return 0 }
    let span = max(60, windowEnd.timeIntervalSince(lastWakeDate))
    return min(1.25, max(0, now.timeIntervalSince(lastWakeDate) / span))
  }

  /// Normalized start/end (`0...1`) of the shaded sleep window bracket along the timeline bar.
  public var bracketRange: ClosedRange<Double> {
    guard let lastWakeDate else { return 0.75...0.95 }
    let span = max(60, windowEnd.timeIntervalSince(lastWakeDate))
    let lo = min(0.95, max(0.0, windowStart.timeIntervalSince(lastWakeDate) / span))
    return lo...1.0
  }
}

public enum SleepWindowEngine {
  public static let minimumShortNapThresholdMinutes = 45
  public static let minimumCountedNapMinutes = 20
  public static let earliestBedtimeBufferMinutes = 75
  public static let defaultDayWakeStartHour = 5
  public static let nightWakeMorningCutoffMinutes = 7 * 60 + 30
  public static let maxNightWakeGapMinutes = 180

  private static func shortNapTrimMinutes(forNapDurationMinutes minutes: Int) -> Int {
    guard minutes > 0 && minutes < minimumShortNapThresholdMinutes else { return 0 }
    let rawTrim = Double(minimumShortNapThresholdMinutes - minutes) * 0.6
    return min(20, max(5, Int(rawTrim.rounded())))
  }

  public static func baseline(forAgeMonths months: Int) -> AgeSleepBaseline {
    switch months {
    case ...1:
      return AgeSleepBaseline(
        defaultNapCount: 5,
        wakeWindowMinutes: [50, 55, 60, 60, 65, 70],
        daySleepGoalMinutes: 270...360
      )
    case 2:
      return AgeSleepBaseline(
        defaultNapCount: 4,
        wakeWindowMinutes: [65, 75, 80, 85, 90],
        daySleepGoalMinutes: 240...300
      )
    case 3:
      return AgeSleepBaseline(
        defaultNapCount: 4,
        wakeWindowMinutes: [85, 95, 100, 105, 115],
        daySleepGoalMinutes: 225...285
      )
    case 4:
      return AgeSleepBaseline(
        defaultNapCount: 4,
        wakeWindowMinutes: [100, 110, 115, 120, 130],
        daySleepGoalMinutes: 210...255
      )
    case 5:
      // 5 months / 3 naps: 2h / 2h15 / 2h30 / 2h45
      return AgeSleepBaseline(
        defaultNapCount: 3,
        wakeWindowMinutes: [120, 135, 150, 165],
        daySleepGoalMinutes: 180...210
      )
    case 6:
      return AgeSleepBaseline(
        defaultNapCount: 3,
        wakeWindowMinutes: [130, 145, 160, 175],
        daySleepGoalMinutes: 170...205
      )
    case 7...8:
      return AgeSleepBaseline(
        defaultNapCount: 2,
        wakeWindowMinutes: [165, 195, 225],
        daySleepGoalMinutes: 150...195
      )
    case 9...10:
      return AgeSleepBaseline(
        defaultNapCount: 2,
        wakeWindowMinutes: [180, 210, 240],
        daySleepGoalMinutes: 150...180
      )
    case 11...13:
      return AgeSleepBaseline(
        defaultNapCount: 2,
        wakeWindowMinutes: [195, 225, 255],
        daySleepGoalMinutes: 135...180
      )
    case 14...17:
      return AgeSleepBaseline(
        defaultNapCount: 1,
        wakeWindowMinutes: [285, 315],
        daySleepGoalMinutes: 90...150
      )
    default:
      return AgeSleepBaseline(
        defaultNapCount: 1,
        wakeWindowMinutes: [315, 345],
        daySleepGoalMinutes: 75...135
      )
    }
  }

  /// Resolves the wake windows array matching `targetNapCount` (`count == targetNapCount + 1`).
  public static func resolvedBaseWakeWindows(
    profile: BabyProfileData,
    ageMonths: Int
  ) -> (napCount: Int, windows: [Int], goal: ClosedRange<Int>) {
    let base = baseline(forAgeMonths: ageMonths)
    let napCount = profile.targetNapCount.map { max(1, min(5, $0)) } ?? base.defaultNapCount

    if let custom = profile.customWakeWindowMinutes, custom.count == napCount + 1 {
      return (napCount, custom.map { max(30, min(480, $0)) }, base.daySleepGoalMinutes)
    }

    if napCount == base.defaultNapCount {
      return (napCount, base.wakeWindowMinutes, base.daySleepGoalMinutes)
    }

    // Interpolate linearly from the age baseline's first and last wake windows.
    let first = base.wakeWindowMinutes.first ?? 120
    let last = base.wakeWindowMinutes.last ?? 165
    let totalSlots = napCount + 1
    let windows: [Int] = (0..<totalSlots).map { idx in
      guard totalSlots > 1 else { return first }
      let t = Double(idx) / Double(totalSlots - 1)
      let raw = Double(first) + t * Double(last - first)
      return Int((raw / 5.0).rounded() * 5.0)
    }
    return (napCount, windows, base.daySleepGoalMinutes)
  }

  public static func predict(
    for profile: BabyProfileData,
    sessions: [SleepSessionData],
    now: Date = .now,
    calendar: Calendar = .current
  ) -> SleepWindowPrediction? {
    let babySessions = sessions
      .filter { $0.babyID == profile.id }
      .sorted { $0.startDate < $1.startDate }

    let ageMonths = profile.ageInMonths(asOf: now, calendar: calendar)
    let (napCount, baseWindows, daySleepGoal) = resolvedBaseWakeWindows(profile: profile, ageMonths: ageMonths)

    let dayStart = calendar.startOfDay(for: now)
    let morningCutoff = calendar.date(byAdding: .hour, value: defaultDayWakeStartHour, to: dayStart) ?? dayStart
    let noonCutoff = calendar.date(byAdding: .hour, value: 12, to: dayStart) ?? dayStart

    let completedSessions = babySessions.compactMap { session -> (SleepSessionData, Date)? in
      guard let end = session.endDate, end <= now.addingTimeInterval(5) else { return nil }
      return (session, end)
    }

    // Find today's morning wake boundary (end of last night sleep between 05:00 and 12:00, or 05:00).
    let morningWakeToday = completedSessions
      .filter { $0.0.kind == .night && $0.1 >= morningCutoff && $0.1 <= noonCutoff }
      .map(\.1)
      .max() ?? morningCutoff

    let completedNapsToday = completedSessions
      .filter { $0.0.kind == .nap && $0.0.startDate >= morningWakeToday && $0.1 <= now.addingTimeInterval(5) }
      .map(\.0)

    let countedNapsToday = completedNapsToday.filter { $0.durationMinutes(asOf: now) >= minimumCountedNapMinutes }
    let completedNapSlotCount = countedNapsToday.count
    let todayDaySleepMinutes = completedNapsToday.reduce(0) { $0 + $1.durationMinutes(asOf: now) }

    let bedtimeTarget = calendar.date(
      byAdding: .minute,
      value: profile.bedtimeMinutesFromMidnight,
      to: dayStart
    ) ?? dayStart
    let earliestBedtime = bedtimeTarget.addingTimeInterval(TimeInterval(-earliestBedtimeBufferMinutes * 60))
    let maxNapCount = napCount + 2

    // Case 1: Baby is currently sleeping.
    if let active = babySessions.last(where: { $0.isActive }) {
      let activeLabel: String
      var wakeBy: Date?
      var capMinutes: Int?

      if active.kind == .night {
        activeLabel = "Night"
      } else {
        let napNumber = completedNapSlotCount + 1
        activeLabel = "Nap \(napNumber)"
        if napNumber >= napCount {
          let finalWW = baseWindows.last ?? 165
          capMinutes = dynamicLastNapCapMinutes(
            configuredCap: profile.capLastNapMinutes,
            napStart: active.startDate,
            finalWakeWindowMinutes: finalWW,
            bedtimeTarget: bedtimeTarget,
            priorDaySleepMinutes: todayDaySleepMinutes,
            daySleepGoal: daySleepGoal
          )
          if let capMinutes {
            wakeBy = active.startDate.addingTimeInterval(TimeInterval(capMinutes * 60))
          }
        }
      }

      let elapsed = active.durationMinutes(asOf: now)
      let currentDaySleep = active.kind == .nap ? todayDaySleepMinutes + elapsed : todayDaySleepMinutes

      let activeUpcoming: [UpcomingSleepSlot]
      let activeEstimatedBedtime: Date?
      if active.kind == .nap {
        let activeSlotIndex = completedNapSlotCount
        let projectedActiveEnd: Date
        if let wakeBy {
          projectedActiveEnd = max(now, wakeBy)
        } else {
          let expectedDuration = activeSlotIndex == 0 ? 75 : 65
          projectedActiveEnd = max(
            now.addingTimeInterval(10 * 60),
            active.startDate.addingTimeInterval(TimeInterval(expectedDuration * 60))
          )
        }
        let projectedActiveDuration = max(
          elapsed,
          Int(projectedActiveEnd.timeIntervalSince(active.startDate) / 60)
        )
        let daySleepAfterActive = todayDaySleepMinutes + projectedActiveDuration
        let projected = projectRemainingSlots(
          startingAtSlot: activeSlotIndex + 1,
          afterEndTime: projectedActiveEnd,
          priorDaySleepMinutes: daySleepAfterActive,
          napCount: napCount,
          baseWindows: baseWindows,
          offsetMinutes: profile.sweetSpotOffsetMinutes,
          configuredCap: profile.capLastNapMinutes,
          bedtimeTarget: bedtimeTarget,
          daySleepGoal: daySleepGoal,
          lastNapDurationMinutes: projectedActiveDuration
        )
        activeUpcoming = projected.slots
        activeEstimatedBedtime = projected.estimatedBedtime
      } else {
        activeUpcoming = []
        activeEstimatedBedtime = nil
      }

      return SleepWindowPrediction(
        isActiveSleep: true,
        activeSession: active,
        label: activeLabel,
        kind: active.kind,
        targetNapCount: napCount,
        completedNapsToday: completedNapSlotCount,
        lastWakeDate: nil,
        awakeMinutes: 0,
        predictedWakeWindowMinutes: 0,
        windowCenter: active.startDate,
        windowStart: active.startDate,
        windowEnd: wakeBy ?? active.startDate,
        recommendedWakeBy: wakeBy,
        recommendedNapCapMinutes: capMinutes,
        estimatedBedtime: activeEstimatedBedtime,
        todayDaySleepMinutes: currentDaySleep,
        daySleepGoalMinutes: daySleepGoal,
        shortNapAdjustmentMinutes: 0,
        usedPersonalSamples: 0,
        baselineWakeWindowsMinutes: baseWindows,
        upcomingSlots: activeUpcoming
      )
    }

    // Case 2: Baby is awake — calculate next sleep window.
    guard let lastCompleted = completedSessions.last else {
      return nil
    }

    let lastSession = lastCompleted.0
    let lastWake = lastCompleted.1
    let awakeMinutes = max(0, Int(now.timeIntervalSince(lastWake) / 60))

    let isOvernightTime: (Date) -> Bool = { date in
      let comps = calendar.dateComponents([.hour, .minute], from: date)
      let minutesFromMidnight = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
      if minutesFromMidnight >= 18 * 60 || minutesFromMidnight < nightWakeMorningCutoffMinutes {
        return true
      }
      let dStart = calendar.startOfDay(for: date)
      let dBedtime = calendar.date(byAdding: .minute, value: profile.bedtimeMinutesFromMidnight, to: dStart) ?? dStart
      let dEarliest = dBedtime.addingTimeInterval(TimeInterval(-earliestBedtimeBufferMinutes * 60))
      return date >= dEarliest
    }
    let isNightWake = lastSession.kind == .night
      && awakeMinutes <= maxNightWakeGapMinutes
      && isOvernightTime(lastWake)
      && isOvernightTime(now)
    if isNightWake {
      return SleepWindowPrediction(
        isActiveSleep: false,
        activeSession: nil,
        label: "Night",
        kind: .night,
        targetNapCount: napCount,
        completedNapsToday: completedNapSlotCount,
        lastWakeDate: lastWake,
        awakeMinutes: awakeMinutes,
        predictedWakeWindowMinutes: 0,
        windowCenter: lastWake,
        windowStart: lastWake,
        windowEnd: lastWake,
        recommendedWakeBy: nil,
        recommendedNapCapMinutes: nil,
        estimatedBedtime: nil,
        todayDaySleepMinutes: todayDaySleepMinutes,
        daySleepGoalMinutes: daySleepGoal,
        shortNapAdjustmentMinutes: 0,
        usedPersonalSamples: 0,
        baselineWakeWindowsMinutes: baseWindows,
        upcomingSlots: [],
        isNightWake: true,
        lastCompletedSession: lastSession
      )
    }

    // Short-nap adjustment: trim next wake window after a catnap (< 45 min).
    let shortNapAdjustment = lastSession.kind == .nap
      ? shortNapTrimMinutes(forNapDurationMinutes: lastSession.durationMinutes(asOf: now))
      : 0

    let completedSessionModels = completedSessions.map(\.0)
    func computePredictedWW(forSlot slot: Int) -> (minutes: Int, samples: Int) {
      let baseWindow = baseWindows[min(slot, baseWindows.count - 1)]
      var ww = baseWindow
      var samplesCount = 0
      if profile.customWakeWindowMinutes == nil {
        let samples = collectSlotWakeWindowSamples(
          sessions: completedSessionModels,
          slotIndex: slot,
          daysBack: 10,
          before: now,
          calendar: calendar
        )
        samplesCount = samples.count
        if samples.count >= 3, let median = median(samples) {
          let blended = Int((0.6 * median + 0.4 * Double(baseWindow)).rounded())
          ww = max(baseWindow - 35, min(baseWindow + 35, blended))
        }
      }
      if shortNapAdjustment > 0 {
        ww = max(45, ww - shortNapAdjustment)
      }
      ww = max(45, ww + profile.sweetSpotOffsetMinutes)
      return (ww, samplesCount)
    }

    var isBedtime = completedNapSlotCount >= napCount
    if isBedtime {
      let bedtimeCandidate = computePredictedWW(forSlot: napCount)
      let candidateBedtime = lastWake.addingTimeInterval(TimeInterval(bedtimeCandidate.minutes * 60))
      if candidateBedtime < earliestBedtime && completedNapSlotCount < maxNapCount {
        isBedtime = false
      }
    }

    let slotIndex = isBedtime ? napCount : min(completedNapSlotCount, max(0, napCount - 1))
    let kind: SleepKind = isBedtime ? .night : .nap
    let label = isBedtime ? "Bedtime" : "Nap \(completedNapSlotCount + 1)"

    let (predictedWW, usedSamples) = computePredictedWW(forSlot: slotIndex)

    let windowCenter = lastWake.addingTimeInterval(TimeInterval(predictedWW * 60))
    let windowStart = windowCenter.addingTimeInterval(-5 * 60)
    let windowEnd = windowCenter.addingTimeInterval(10 * 60)

    let isLastNap = !isBedtime && (completedNapSlotCount >= napCount - 1)
    let finalWW = baseWindows.last ?? 165
    let recommendedCap: Int? = isLastNap
      ? dynamicLastNapCapMinutes(
          configuredCap: profile.capLastNapMinutes,
          napStart: windowCenter,
          finalWakeWindowMinutes: finalWW,
          bedtimeTarget: bedtimeTarget,
          priorDaySleepMinutes: todayDaySleepMinutes,
          daySleepGoal: daySleepGoal
        )
      : nil
    let recommendedWakeBy = recommendedCap.map { windowCenter.addingTimeInterval(TimeInterval($0 * 60)) }

    // Project remaining upcoming slots & estimated bedtime.
    var upcoming: [UpcomingSleepSlot] = []
    upcoming.append(
      UpcomingSleepSlot(
        id: isBedtime ? "bedtime" : "nap-\(completedNapSlotCount + 1)",
        label: label,
        kind: kind,
        targetTime: windowCenter,
        suggestedCapMinutes: recommendedCap
      )
    )

    var estimatedBedtime: Date? = isBedtime ? windowCenter : nil

    if !isBedtime {
      let expectedDuration: Int
      if isLastNap {
        expectedDuration = recommendedCap ?? (completedNapSlotCount >= napCount ? 30 : 45)
      } else {
        expectedDuration = slotIndex == 0 ? 75 : 65
      }
      let napEnd = windowCenter.addingTimeInterval(TimeInterval(expectedDuration * 60))
      let projected = projectRemainingSlots(
        startingAtSlot: completedNapSlotCount + 1,
        afterEndTime: napEnd,
        priorDaySleepMinutes: todayDaySleepMinutes + expectedDuration,
        napCount: napCount,
        baseWindows: baseWindows,
        offsetMinutes: profile.sweetSpotOffsetMinutes,
        configuredCap: profile.capLastNapMinutes,
        bedtimeTarget: bedtimeTarget,
        daySleepGoal: daySleepGoal,
        lastNapDurationMinutes: expectedDuration
      )
      upcoming.append(contentsOf: projected.slots)
      estimatedBedtime = projected.estimatedBedtime
    }

    return SleepWindowPrediction(
      isActiveSleep: false,
      activeSession: nil,
      label: label,
      kind: kind,
      targetNapCount: napCount,
      completedNapsToday: completedNapSlotCount,
      lastWakeDate: lastWake,
      awakeMinutes: awakeMinutes,
      predictedWakeWindowMinutes: predictedWW,
      windowCenter: windowCenter,
      windowStart: windowStart,
      windowEnd: windowEnd,
      recommendedWakeBy: recommendedWakeBy,
      recommendedNapCapMinutes: recommendedCap,
      estimatedBedtime: estimatedBedtime,
      todayDaySleepMinutes: todayDaySleepMinutes,
      daySleepGoalMinutes: daySleepGoal,
      shortNapAdjustmentMinutes: shortNapAdjustment,
      usedPersonalSamples: usedSamples,
      baselineWakeWindowsMinutes: baseWindows,
      upcomingSlots: upcoming,
      isNightWake: false,
      lastCompletedSession: lastSession
    )
  }

  private static func projectRemainingSlots(
    startingAtSlot startSlot: Int,
    afterEndTime endTime: Date,
    priorDaySleepMinutes: Int,
    napCount: Int,
    baseWindows: [Int],
    offsetMinutes: Int,
    configuredCap: Int?,
    bedtimeTarget: Date,
    daySleepGoal: ClosedRange<Int>,
    lastNapDurationMinutes: Int? = nil
  ) -> (slots: [UpcomingSleepSlot], estimatedBedtime: Date?) {
    let finalWW = baseWindows.last ?? 165
    let earliestBedtime = bedtimeTarget.addingTimeInterval(TimeInterval(-earliestBedtimeBufferMinutes * 60))
    let maxNapCount = napCount + 2
    var upcoming: [UpcomingSleepSlot] = []
    var projectedDaySleepMinutes = priorDaySleepMinutes
    var previousShortNapTrim = lastNapDurationMinutes.map(shortNapTrimMinutes(forNapDurationMinutes:)) ?? 0
    var currentSlot = startSlot
    var cursorEnd = endTime
    var estimatedBedtime: Date?

    while currentSlot <= maxNapCount {
      if currentSlot >= napCount {
        let bedtimeWW = max(45, finalWW + offsetMinutes - previousShortNapTrim)
        let candidateBedtime = cursorEnd.addingTimeInterval(TimeInterval(bedtimeWW * 60))
        if candidateBedtime >= earliestBedtime || currentSlot >= maxNapCount {
          upcoming.append(
            UpcomingSleepSlot(
              id: "bedtime",
              label: "Bedtime",
              kind: .night,
              targetTime: candidateBedtime,
              suggestedCapMinutes: nil
            )
          )
          estimatedBedtime = candidateBedtime
          break
        }

        let napWW = max(45, baseWindows[max(0, napCount - 1)] + offsetMinutes - previousShortNapTrim)
        let nextStart = cursorEnd.addingTimeInterval(TimeInterval(napWW * 60))
        let slotCap = dynamicLastNapCapMinutes(
          configuredCap: configuredCap,
          napStart: nextStart,
          finalWakeWindowMinutes: finalWW,
          bedtimeTarget: bedtimeTarget,
          priorDaySleepMinutes: projectedDaySleepMinutes,
          daySleepGoal: daySleepGoal
        )
        upcoming.append(
          UpcomingSleepSlot(
            id: "nap-\(currentSlot + 1)",
            label: "Nap \(currentSlot + 1)",
            kind: .nap,
            targetTime: nextStart,
            suggestedCapMinutes: slotCap
          )
        )
        let expectedDuration = slotCap ?? 30
        previousShortNapTrim = shortNapTrimMinutes(forNapDurationMinutes: expectedDuration)
        projectedDaySleepMinutes += expectedDuration
        cursorEnd = nextStart.addingTimeInterval(TimeInterval(expectedDuration * 60))
        currentSlot += 1
        continue
      }

      let napWW = max(45, baseWindows[min(currentSlot, baseWindows.count - 1)] + offsetMinutes - previousShortNapTrim)
      let nextStart = cursorEnd.addingTimeInterval(TimeInterval(napWW * 60))
      let isLastNap = currentSlot == napCount - 1
      let slotCap = isLastNap
        ? dynamicLastNapCapMinutes(
            configuredCap: configuredCap,
            napStart: nextStart,
            finalWakeWindowMinutes: finalWW,
            bedtimeTarget: bedtimeTarget,
            priorDaySleepMinutes: projectedDaySleepMinutes,
            daySleepGoal: daySleepGoal
          )
        : nil

      upcoming.append(
        UpcomingSleepSlot(
          id: "nap-\(currentSlot + 1)",
          label: "Nap \(currentSlot + 1)",
          kind: .nap,
          targetTime: nextStart,
          suggestedCapMinutes: slotCap
        )
      )

      let expectedDuration: Int
      if isLastNap {
        expectedDuration = slotCap ?? 45
      } else {
        expectedDuration = currentSlot == 0 ? 75 : 65
      }
      previousShortNapTrim = shortNapTrimMinutes(forNapDurationMinutes: expectedDuration)
      projectedDaySleepMinutes += expectedDuration
      cursorEnd = nextStart.addingTimeInterval(TimeInterval(expectedDuration * 60))
      currentSlot += 1
    }

    return (upcoming, estimatedBedtime)
  }

  /// Dynamically caps the final nap so `napEnd + finalWW <= bedtimeTarget + 30m`, never below 25m.
  /// When earlier naps were short, lets the cap expand up to 120m to recover toward the daily sleep goal.
  private static func dynamicLastNapCapMinutes(
    configuredCap: Int?,
    napStart: Date,
    finalWakeWindowMinutes: Int,
    bedtimeTarget: Date,
    priorDaySleepMinutes: Int,
    daySleepGoal: ClosedRange<Int>
  ) -> Int? {
    let hardLatestBedtime = bedtimeTarget.addingTimeInterval(30 * 60)
    let maxNapEnd = hardLatestBedtime.addingTimeInterval(TimeInterval(-finalWakeWindowMinutes * 60))
    let bedtimeCeiling = Int(maxNapEnd.timeIntervalSince(napStart) / 60)

    if let configuredCap {
      let shortfallToMinGoal = max(0, daySleepGoal.lowerBound - priorDaySleepMinutes)
      let catchUpCap = min(120, max(configuredCap, shortfallToMinGoal))
      return max(25, min(catchUpCap, bedtimeCeiling))
    }
    return bedtimeCeiling < 90 ? max(25, bedtimeCeiling) : nil
  }

  private static func collectSlotWakeWindowSamples(
    sessions: [SleepSessionData],
    slotIndex: Int,
    daysBack: Int,
    before now: Date,
    calendar: Calendar
  ) -> [Double] {
    guard let startCutoff = calendar.date(byAdding: .day, value: -daysBack, to: calendar.startOfDay(for: now)) else {
      return []
    }
    let relevant = sessions
      .filter { $0.endDate != nil && $0.startDate >= startCutoff && $0.endDate! <= now }
      .sorted { $0.startDate < $1.startDate }

    var samples: [Double] = []
    var currentSlot = 0
    var previousEnd: Date?
    var previousKind: SleepKind?
    var previousDurationMinutes: Int?

    for session in relevant {
      guard let end = session.endDate else { continue }
      if let prevEnd = previousEnd, let prevKind = previousKind {
        let gapMinutes = session.startDate.timeIntervalSince(prevEnd) / 60
        let isValidWakeGap = gapMinutes >= 45 && gapMinutes <= 420
        if isValidWakeGap {
          if prevKind == .night && session.kind == .nap {
            currentSlot = 0
            if slotIndex == 0 {
              samples.append(gapMinutes)
            }
          } else if prevKind == .nap && session.kind == .nap {
            if (previousDurationMinutes ?? 0) >= minimumCountedNapMinutes {
              currentSlot += 1
              if currentSlot == slotIndex {
                samples.append(gapMinutes)
              }
            }
          } else if prevKind == .nap && session.kind == .night {
            if (previousDurationMinutes ?? 0) >= minimumCountedNapMinutes {
              currentSlot += 1
              if currentSlot == slotIndex {
                samples.append(gapMinutes)
              }
            }
          }
        }
      }

      if session.kind == .night {
        let endHour = calendar.component(.hour, from: end)
        if endHour >= defaultDayWakeStartHour && endHour <= 11 {
          currentSlot = 0
        }
      }
      previousEnd = end
      previousKind = session.kind
      previousDurationMinutes = Int(end.timeIntervalSince(session.startDate) / 60)
    }

    return samples
  }

  private static func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let sorted = values.sorted()
    let mid = sorted.count / 2
    if sorted.count % 2 == 0 {
      return (sorted[mid - 1] + sorted[mid]) / 2.0
    }
    return sorted[mid]
  }
}
