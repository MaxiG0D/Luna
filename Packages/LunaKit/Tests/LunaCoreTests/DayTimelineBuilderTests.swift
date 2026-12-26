import Foundation
import LunaCore
import Testing

@Suite("DayTimelineBuilder Tests")
struct DayTimelineBuilderTests {
  private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 0)!
    return c
  }()

  private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  @Test("Splits midnight-crossing sleep cleanly into two calendar days")
  func splitsMidnightCrossing() {
    let babyID = UUID()
    let overnight = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 25, 20, 0),
      endDate: date(2026, 12, 26, 6, 30),
      kind: .night
    )
    let days = DayTimelineBuilder.buildDays(
      sessions: [overnight],
      days: 2,
      endingAt: date(2026, 12, 26, 12, 0),
      calendar: cal
    )
    #expect(days.count == 2)
    #expect(days[0].segments.count == 1)
    #expect(days[0].segments[0].startHour == 20.0)
    #expect(days[0].segments[0].endHour == 24.0)
    #expect(days[1].segments.count == 1)
    #expect(days[1].segments[0].startHour == 0.0)
    #expect(days[1].segments[0].endHour == 6.5)
  }

  @Test("Handles open active sleep session up to now")
  func handlesActiveSession() {
    let babyID = UUID()
    let activeNap = SleepSessionData(
      babyID: babyID,
      startDate: date(2026, 12, 26, 13, 0),
      endDate: nil,
      kind: .nap
    )
    let days = DayTimelineBuilder.buildDays(
      sessions: [activeNap],
      days: 1,
      endingAt: date(2026, 12, 26, 13, 45),
      calendar: cal
    )
    #expect(days.count == 1)
    #expect(days[0].segments.first?.isActive == true)
    #expect(days[0].segments.first?.endHour == 13.75)
  }
}
