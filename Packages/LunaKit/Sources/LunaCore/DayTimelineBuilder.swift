import Foundation

public struct SleepBarSegment: Identifiable, Sendable, Equatable {
  public let id: String
  public let sessionID: UUID?
  public let day: Date
  /// Fractional hours from midnight (`0.0...24.0`).
  public let startHour: Double
  public let endHour: Double
  public let kind: SleepKind
  public let isPredicted: Bool
  public let isActive: Bool

  public init(
    id: String,
    sessionID: UUID?,
    day: Date,
    startHour: Double,
    endHour: Double,
    kind: SleepKind,
    isPredicted: Bool = false,
    isActive: Bool = false
  ) {
    self.id = id
    self.sessionID = sessionID
    self.day = day
    self.startHour = startHour
    self.endHour = endHour
    self.kind = kind
    self.isPredicted = isPredicted
    self.isActive = isActive
  }
}

public struct WakeNotch: Identifiable, Sendable, Equatable {
  public let id: String
  public let day: Date
  public let hour: Double
  public let date: Date

  public init(id: String, day: Date, hour: Double, date: Date) {
    self.id = id
    self.day = day
    self.hour = hour
    self.date = date
  }
}

public struct DayTimeline: Identifiable, Sendable, Equatable {
  public let date: Date
  public let isToday: Bool
  public let segments: [SleepBarSegment]
  public let wakeNotches: [WakeNotch]
  public let sessions: [SleepSessionData]
  public let totalNapMinutes: Int
  public let totalNightMinutes: Int

  public var id: Date { date }
}

public enum DayTimelineBuilder {
  public static func buildDays(
    sessions: [SleepSessionData],
    days: Int,
    endingAt now: Date = .now,
    prediction: SleepWindowPrediction? = nil,
    calendar: Calendar = .current
  ) -> [DayTimeline] {
    let clampedDays = max(1, days)
    let todayStart = calendar.startOfDay(for: now)
    let sorted = sessions.sorted { $0.startDate < $1.startDate }

    // Detect overnight wake gaps across all sessions so midnight crossings never hide wakes.
    var wakeEvents: [Date] = []
    let endedOvernight = sorted.filter { $0.endDate != nil && NightWakeAnalyzer.isOvernightSegment($0, calendar: calendar) }
    for idx in 0..<max(0, endedOvernight.count - 1) {
      guard let segEnd = endedOvernight[idx].endDate else { continue }
      let nextStart = endedOvernight[idx + 1].startDate
      let gapMin = nextStart.timeIntervalSince(segEnd) / 60
      if gapMin > 0 && gapMin <= Double(NightWakeAnalyzer.maxWakeGapMinutes) {
        wakeEvents.append(segEnd)
      }
    }

    var results: [DayTimeline] = []
    for offset in stride(from: clampedDays - 1, through: 0, by: -1) {
      guard let dayStart = calendar.date(byAdding: .day, value: -offset, to: todayStart),
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
      else { continue }

      let isToday = offset == 0
      var segments: [SleepBarSegment] = []
      var daySessions: [SleepSessionData] = []
      var napMinutes = 0
      var nightMinutes = 0

      for session in sorted {
        let effectiveEnd = session.endDate ?? now
        guard effectiveEnd > dayStart && session.startDate < dayEnd else { continue }

        let clippedStart = max(session.startDate, dayStart)
        let clippedEnd = min(effectiveEnd, dayEnd)
        let startHour = clippedStart.timeIntervalSince(dayStart) / 3600.0
        let endHour = clippedEnd.timeIntervalSince(dayStart) / 3600.0

        guard endHour > startHour else { continue }

        segments.append(
          SleepBarSegment(
            id: "\(session.id.uuidString)-\(Int(dayStart.timeIntervalSince1970))",
            sessionID: session.id,
            day: dayStart,
            startHour: startHour,
            endHour: endHour,
            kind: session.kind,
            isPredicted: false,
            isActive: session.isActive
          )
        )
        daySessions.append(session)

        let clippedMin = Int(clippedEnd.timeIntervalSince(clippedStart) / 60)
        if session.kind == .nap {
          napMinutes += clippedMin
        } else {
          nightMinutes += clippedMin
        }
      }

      if isToday, let prediction, prediction.activeSession?.kind != .night, !prediction.isNightWake {
        for slot in prediction.upcomingSlots {
          guard slot.targetTime >= dayStart && slot.targetTime < dayEnd else { continue }
          let durationHours: Double = slot.kind == .night
            ? 4.5
            : Double(slot.suggestedCapMinutes ?? 60) / 60.0
          let end = min(dayEnd, slot.targetTime.addingTimeInterval(durationHours * 3600))
          let startHour = slot.targetTime.timeIntervalSince(dayStart) / 3600.0
          let endHour = end.timeIntervalSince(dayStart) / 3600.0
          if endHour > startHour {
            segments.append(
              SleepBarSegment(
                id: "pred-\(slot.id)-\(Int(dayStart.timeIntervalSince1970))",
                sessionID: nil,
                day: dayStart,
                startHour: startHour,
                endHour: endHour,
                kind: slot.kind,
                isPredicted: true,
                isActive: false
              )
            )
          }
        }
      }

      let notches = wakeEvents.compactMap { wake -> WakeNotch? in
        guard wake >= dayStart && wake < dayEnd else { return nil }
        let hour = wake.timeIntervalSince(dayStart) / 3600.0
        return WakeNotch(
          id: "wake-\(Int(wake.timeIntervalSince1970))",
          day: dayStart,
          hour: hour,
          date: wake
        )
      }

      results.append(
        DayTimeline(
          date: dayStart,
          isToday: isToday,
          segments: segments,
          wakeNotches: notches,
          sessions: daySessions,
          totalNapMinutes: napMinutes,
          totalNightMinutes: nightMinutes
        )
      )
    }

    return results
  }
}
