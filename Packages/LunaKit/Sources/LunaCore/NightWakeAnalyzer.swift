import Foundation

public struct NightSummary: Identifiable, Sendable, Equatable {
  /// The calendar start-of-day of the evening when the night began.
  public let date: Date
  public let bedtime: Date
  public let morningWake: Date
  public let totalNightSleepMinutes: Int
  public let longestStretchMinutes: Int
  public let wakeCount: Int
  public let wakeDates: [Date]
  public let falseStartCount: Int
  public let totalNightAwakeMinutes: Int
  public let precedingDaySleepMinutes: Int
  public let finalWakeWindowMinutes: Int?
  public let wakeTags: [WakeTag]

  public var id: Date { date }
}

public struct WakeClusterBucket: Identifiable, Sendable, Equatable {
  public let id: String
  public let label: String
  public let count: Int
  public let percentage: Double

  public init(id: String, label: String, count: Int, percentage: Double) {
    self.id = id
    self.label = label
    self.count = count
    self.percentage = percentage
  }
}

public struct DaytimeBalanceComparison: Sendable, Equatable {
  public let nightCount: Int
  public let averageDaySleepMinutes: Int
  public let averageFinalWakeWindowMinutes: Int?

  public init(nightCount: Int, averageDaySleepMinutes: Int, averageFinalWakeWindowMinutes: Int?) {
    self.nightCount = nightCount
    self.averageDaySleepMinutes = averageDaySleepMinutes
    self.averageFinalWakeWindowMinutes = averageFinalWakeWindowMinutes
  }
}

public struct WakeTagFrequency: Identifiable, Sendable, Equatable {
  public let tag: WakeTag
  public let count: Int

  public var id: WakeTag { tag }
}

public struct ActiveNightSummary: Sendable, Equatable {
  public let bedtimeStart: Date
  public let totalAsleepInterval: TimeInterval
  public let longestStretchInterval: TimeInterval
  public let wakeCount: Int

  public init(
    bedtimeStart: Date,
    totalAsleepInterval: TimeInterval,
    longestStretchInterval: TimeInterval,
    wakeCount: Int
  ) {
    self.bedtimeStart = bedtimeStart
    self.totalAsleepInterval = totalAsleepInterval
    self.longestStretchInterval = longestStretchInterval
    self.wakeCount = wakeCount
  }
}

public struct NightWakingReport: Sendable, Equatable {
  public let rangeDays: Int
  public let nights: [NightSummary]
  public let averageLongestStretchMinutes: Int
  /// Second half of range minus first half (positive = longer stretches).
  public let longestStretchDeltaMinutes: Int
  public let averageWakesPerNight: Double
  /// Second half of range minus first half (negative = fewer wakes).
  public let wakesDelta: Double
  public let averageDaySleepMinutes: Int
  public let averageFinalWakeWindowMinutes: Int?
  public let hourlyWakeClusters: [WakeClusterBucket]
  public let bestNightsBalance: DaytimeBalanceComparison?
  public let roughNightsBalance: DaytimeBalanceComparison?
  public let topWakeTags: [WakeTagFrequency]

  public var hasData: Bool { !nights.isEmpty }
}

public enum NightWakeAnalyzer {
  /// Awake gaps shorter than 150 min (2.5h) between overnight sleep segments count as night wakes.
  public static let maxWakeGapMinutes = 150

  public static func analyze(
    sessions: [SleepSessionData],
    rangeDays: Int,
    endingAt now: Date = .now,
    calendar: Calendar = .current,
    locale: Locale = .current
  ) -> NightWakingReport {
    let clampedDays = max(1, rangeDays)
    let todayStart = calendar.startOfDay(for: now)
    let rangeStart = calendar.date(byAdding: .day, value: -(clampedDays - 1), to: todayStart) ?? todayStart

    let ended = sessions
      .filter { $0.endDate != nil }
      .sorted { $0.startDate < $1.startDate }

    // Group overnight segments by their logical evening date.
    var nightBuckets: [Date: [SleepSessionData]] = [:]
    for session in ended {
      guard isOvernightSegment(session, calendar: calendar) else { continue }
      let eveningDate = logicalEveningDate(for: session.startDate, calendar: calendar)
      guard eveningDate >= rangeStart && eveningDate <= todayStart else { continue }
      nightBuckets[eveningDate, default: []].append(session)
    }

    let napsByDay: [Date: [SleepSessionData]] = Dictionary(
      grouping: ended.filter { !isOvernightSegment($0, calendar: calendar) }
    ) { calendar.startOfDay(for: $0.startDate) }

    var summaries: [NightSummary] = []

    for eveningDate in nightBuckets.keys.sorted() {
      guard let rawSegments = nightBuckets[eveningDate], !rawSegments.isEmpty else { continue }
      let segments = rawSegments.sorted { $0.startDate < $1.startDate }
      guard let bedtime = segments.first?.startDate, let morningWake = segments.compactMap(\.endDate).max() else {
        continue
      }

      var totalSleepMin = 0
      var longestStretchMin = 0
      var totalAwakeMin = 0
      var wakeDates: [Date] = []
      var falseStarts = 0
      var tags: [WakeTag] = []

      for (index, segment) in segments.enumerated() {
        let durMin = segment.durationMinutes(asOf: now)
        totalSleepMin += durMin
        if durMin > longestStretchMin {
          longestStretchMin = durMin
        }
        tags.append(contentsOf: segment.wakeTags)

        if index < segments.count - 1, let segEnd = segment.endDate {
          let nextStart = segments[index + 1].startDate
          let gapMin = Int(nextStart.timeIntervalSince(segEnd) / 60)
          if gapMin > 0 && gapMin <= maxWakeGapMinutes {
            wakeDates.append(segEnd)
            totalAwakeMin += gapMin
            let minsSinceBed = segEnd.timeIntervalSince(bedtime) / 60
            if minsSinceBed >= 25 && minsSinceBed <= 75 {
              falseStarts += 1
            }
          }
        }
      }

      let dayNaps = (napsByDay[eveningDate] ?? []).sorted { $0.startDate < $1.startDate }
      let daySleepMin = dayNaps.reduce(0) { $0 + $1.durationMinutes(asOf: now) }
      let finalWW: Int?
      if let lastNapEnd = dayNaps.last?.endDate {
        let diff = Int(bedtime.timeIntervalSince(lastNapEnd) / 60)
        finalWW = (diff >= 30 && diff <= 480) ? diff : nil
      } else {
        finalWW = nil
      }

      summaries.append(
        NightSummary(
          date: eveningDate,
          bedtime: bedtime,
          morningWake: morningWake,
          totalNightSleepMinutes: totalSleepMin,
          longestStretchMinutes: longestStretchMin,
          wakeCount: wakeDates.count,
          wakeDates: wakeDates,
          falseStartCount: falseStarts,
          totalNightAwakeMinutes: totalAwakeMin,
          precedingDaySleepMinutes: daySleepMin,
          finalWakeWindowMinutes: finalWW,
          wakeTags: tags
        )
      )
    }

    let avgLongest = summaries.isEmpty
      ? 0
      : Int((Double(summaries.reduce(0) { $0 + $1.longestStretchMinutes }) / Double(summaries.count)).rounded())
    let avgWakes = summaries.isEmpty
      ? 0
      : Double(summaries.reduce(0) { $0 + $1.wakeCount }) / Double(summaries.count)

    let splitIndex = max(1, summaries.count / 2)
    let firstHalf = Array(summaries.prefix(splitIndex))
    let secondHalf = Array(summaries.dropFirst(splitIndex))
    let stretchDelta: Int
    let wakesDelta: Double
    if !firstHalf.isEmpty && !secondHalf.isEmpty {
      let fStretch = Double(firstHalf.reduce(0) { $0 + $1.longestStretchMinutes }) / Double(firstHalf.count)
      let sStretch = Double(secondHalf.reduce(0) { $0 + $1.longestStretchMinutes }) / Double(secondHalf.count)
      stretchDelta = Int((sStretch - fStretch).rounded())

      let fWakes = Double(firstHalf.reduce(0) { $0 + $1.wakeCount }) / Double(firstHalf.count)
      let sWakes = Double(secondHalf.reduce(0) { $0 + $1.wakeCount }) / Double(secondHalf.count)
      wakesDelta = sWakes - fWakes
    } else {
      stretchDelta = 0
      wakesDelta = 0
    }

    let nightsWithDayData = summaries.filter { $0.precedingDaySleepMinutes > 0 }
    let avgDaySleep = nightsWithDayData.isEmpty
      ? 0
      : Int((Double(nightsWithDayData.reduce(0) { $0 + $1.precedingDaySleepMinutes }) / Double(nightsWithDayData.count)).rounded())

    let finalWWValues = summaries.compactMap(\.finalWakeWindowMinutes)
    let avgFinalWW = finalWWValues.isEmpty
      ? nil
      : Int((Double(finalWWValues.reduce(0, +)) / Double(finalWWValues.count)).rounded())

    let clusters = buildWakeClusters(from: summaries.flatMap(\.wakeDates), calendar: calendar, locale: locale)

    let best = buildBalance(for: summaries.filter { $0.wakeCount <= 2 && $0.precedingDaySleepMinutes > 0 })
    let rough = buildBalance(for: summaries.filter { $0.wakeCount >= 3 && $0.precedingDaySleepMinutes > 0 })

    var tagCounts: [WakeTag: Int] = [:]
    for night in summaries {
      for tag in night.wakeTags {
        tagCounts[tag, default: 0] += 1
      }
    }
    let unsortedTags: [WakeTagFrequency] = tagCounts.map { pair in
      WakeTagFrequency(tag: pair.key, count: pair.value)
    }
    let topTags: [WakeTagFrequency] = unsortedTags.sorted { lhs, rhs in
      if lhs.count == rhs.count {
        return lhs.tag.displayName < rhs.tag.displayName
      }
      return lhs.count > rhs.count
    }

    return NightWakingReport(
      rangeDays: clampedDays,
      nights: summaries,
      averageLongestStretchMinutes: avgLongest,
      longestStretchDeltaMinutes: stretchDelta,
      averageWakesPerNight: avgWakes,
      wakesDelta: wakesDelta,
      averageDaySleepMinutes: avgDaySleep,
      averageFinalWakeWindowMinutes: avgFinalWW,
      hourlyWakeClusters: clusters,
      bestNightsBalance: best,
      roughNightsBalance: rough,
      topWakeTags: topTags
    )
  }

  public static func isOvernightSegment(_ session: SleepSessionData, calendar: Calendar = .current) -> Bool {
    if session.kind == .night { return true }
    let startHour = calendar.component(.hour, from: session.startDate)
    if startHour >= 18 || startHour < 6 { return true }
    if let end = session.endDate {
      if !calendar.isDate(session.startDate, inSameDayAs: end) { return true }
      if end.timeIntervalSince(session.startDate) >= 3.5 * 3600 { return true }
    }
    return false
  }

  public static func logicalEveningDate(for startDate: Date, calendar: Calendar = .current) -> Date {
    let day = calendar.startOfDay(for: startDate)
    let hour = calendar.component(.hour, from: startDate)
    if hour < 8 {
      return calendar.date(byAdding: .day, value: -1, to: day) ?? day
    }
    return day
  }

  /// Summarizes the ongoing night sleep cluster ending with `activeSession`.
  /// Consecutive `.night` segments separated by <= 3 hours belong to the same night.
  public static func currentNightSummary(
    sessions: [SleepSessionData],
    activeSession: SleepSessionData,
    now: Date = .now
  ) -> ActiveNightSummary {
    let cluster = nightCluster(endingAt: activeSession, sessions: sessions)
    let bedtimeStart = cluster.first?.startDate ?? activeSession.startDate
    let durations = cluster.map { $0.duration(asOf: now) }
    let total = durations.reduce(0, +)
    let longest = durations.max() ?? 0
    return ActiveNightSummary(
      bedtimeStart: bedtimeStart,
      totalAsleepInterval: total,
      longestStretchInterval: longest,
      wakeCount: max(0, cluster.count - 1)
    )
  }

  /// Summarizes the ongoing night while the baby is awake after `lastNightSession`.
  /// Consecutive `.night` segments separated by <= 3 hours belong to the same night.
  public static func currentNightSummary(
    sessions: [SleepSessionData],
    lastNightSession: SleepSessionData
  ) -> ActiveNightSummary {
    let cluster = nightCluster(endingAt: lastNightSession, sessions: sessions)
    let bedtimeStart = cluster.first?.startDate ?? lastNightSession.startDate
    let durations = cluster.map { $0.duration(asOf: $0.endDate ?? lastNightSession.endDate ?? .now) }
    let total = durations.reduce(0, +)
    let longest = durations.max() ?? 0
    return ActiveNightSummary(
      bedtimeStart: bedtimeStart,
      totalAsleepInterval: total,
      longestStretchInterval: longest,
      wakeCount: cluster.count
    )
  }

  private static func nightCluster(
    endingAt target: SleepSessionData,
    sessions: [SleepSessionData]
  ) -> [SleepSessionData] {
    let maxClusterGapSeconds: TimeInterval = 3 * 3600
    var priorNights = sessions
      .filter { $0.kind == .night && $0.id != target.id && $0.startDate <= target.startDate }
      .sorted { $0.startDate < $1.startDate }
    priorNights.append(target)

    var cluster: [SleepSessionData] = [target]
    for index in stride(from: priorNights.count - 2, through: 0, by: -1) {
      let candidate = priorNights[index]
      let next = cluster[0]
      let candidateEnd = candidate.endDate ?? next.startDate
      let gap = next.startDate.timeIntervalSince(candidateEnd)
      if gap <= maxClusterGapSeconds {
        cluster.insert(candidate, at: 0)
      } else {
        break
      }
    }
    return cluster
  }

  private static func buildBalance(for nights: [NightSummary]) -> DaytimeBalanceComparison? {
    guard !nights.isEmpty else { return nil }
    let avgDay = Int((Double(nights.reduce(0) { $0 + $1.precedingDaySleepMinutes }) / Double(nights.count)).rounded())
    let wws = nights.compactMap(\.finalWakeWindowMinutes)
    let avgWW = wws.isEmpty ? nil : Int((Double(wws.reduce(0, +)) / Double(wws.count)).rounded())
    return DaytimeBalanceComparison(
      nightCount: nights.count,
      averageDaySleepMinutes: avgDay,
      averageFinalWakeWindowMinutes: avgWW
    )
  }

  private static func buildWakeClusters(
    from wakeDates: [Date],
    calendar: Calendar,
    locale: Locale
  ) -> [WakeClusterBucket] {
    let use24h = SleepFormatting.uses24HourClock(locale: locale)
    let definitions: [(id: String, label: String, hours: Set<Int>)] = [
      ("20-21", use24h ? "20–21" : "8–9p", [19, 20, 21]),
      ("22-23", use24h ? "22–23" : "10–11p", [22, 23]),
      ("00-01", use24h ? "00–01" : "12–1a", [0, 1]),
      ("02-03", use24h ? "02–03" : "2–3a", [2, 3]),
      ("04", use24h ? "04" : "4a", [4]),
      ("05-06", use24h ? "05–06" : "5–6a", [5, 6, 7]),
    ]
    var counts = [String: Int]()
    for date in wakeDates {
      let hour = calendar.component(.hour, from: date)
      if let bucket = definitions.first(where: { $0.hours.contains(hour) }) {
        counts[bucket.id, default: 0] += 1
      }
    }
    let total = max(1, counts.values.reduce(0, +))
    return definitions.map { def in
      let c = counts[def.id, default: 0]
      return WakeClusterBucket(
        id: def.id,
        label: def.label,
        count: c,
        percentage: Double(c) / Double(total)
      )
    }
  }
}
