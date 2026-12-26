import Foundation
import LunaCore
import Testing

@Suite("HuckleberryCSVImporter Tests")
struct HuckleberryCSVImporterTests {
  private let tz = TimeZone(secondsFromGMT: 0)!

  @Test("Parses 8-column Huckleberry export, filters non-sleep rows, extracts tags, and deduplicates")
  func parsesAndDeduplicates() throws {
    let babyID = UUID()
    let csv = #"""
    Type,Start,End,Duration,Start Condition,Start Location,End Condition,Notes
    Feed,2026-12-25 08:00,2026-12-25 08:15,00:15,,,,"Left 15m"
    Sleep,2026-12-25 09:00,2026-12-25 10:15,01:15,Rocked,Crib,Woke happy,"Good nap, linked cycle"
    Sleep,25/12/25 19:30,25/12/26 06:45,11:15,Nursed,Crib,,"Woke once for ""bottle"""
    Sleep,2026-12-25 12:30,2026-12-25 13:15,00:45,Held,Contact,,"Stroller avoided
    slept well"
    """#

    let result = try HuckleberryCSVImporter.parse(csvString: csv, babyID: babyID, timeZone: tz)
    #expect(result.parsedSleepRows == 3)
    #expect(result.newSessions.count == 3)
    #expect(result.skippedNonSleepRows == 1)
    #expect(result.skippedDuplicates == 0)

    let nap = result.newSessions[0]
    #expect(nap.kind == .nap)
    #expect(nap.wakeTags.contains(.rocked))
    #expect(nap.wakeTags.contains(.crib))
    #expect(nap.notes.contains("Good nap, linked cycle"))

    let night = result.newSessions[1]
    #expect(night.kind == .night)
    #expect(night.wakeTags.contains(.fed))

    let contactNap = result.newSessions[2]
    #expect(contactNap.wakeTags.contains(.contact))
    #expect(contactNap.notes.contains("slept well"))

    // Re-importing should deduplicate all 3 entries.
    let reimport = try HuckleberryCSVImporter.parse(
      csvString: csv,
      babyID: babyID,
      existingSessions: result.newSessions,
      timeZone: tz
    )
    #expect(reimport.newSessions.isEmpty)
    #expect(reimport.skippedDuplicates == 3)
  }

  @Test("Export round-trips cleanly through importer")
  func exportRoundTrip() throws {
    let babyID = UUID()
    let cal = Calendar(identifier: .gregorian)
    let start = cal.date(from: DateComponents(timeZone: tz, year: 2026, month: 12, day: 26, hour: 9, minute: 0))!
    let end = cal.date(from: DateComponents(timeZone: tz, year: 2026, month: 12, day: 26, hour: 10, minute: 10))!
    let original = [
      SleepSessionData(babyID: babyID, startDate: start, endDate: end, kind: .nap, wakeTags: [.crib], notes: "Calm wake")
    ]
    let exported = HuckleberryCSVImporter.exportCSV(sessions: original, timeZone: tz)
    let parsed = try HuckleberryCSVImporter.parse(csvString: exported, babyID: babyID, timeZone: tz)
    #expect(parsed.newSessions.count == 1)
    #expect(parsed.newSessions[0].startDate == start)
    #expect(parsed.newSessions[0].endDate == end)
    #expect(parsed.newSessions[0].wakeTags.contains(.crib))
  }

  @Test("Throws descriptive error when required columns are missing")
  func missingColumnsError() {
    #expect(throws: HuckleberryCSVImporter.ImportError.missingRequiredColumns(["end"])) {
      _ = try HuckleberryCSVImporter.parse(csvString: "Type,Start\nSleep,2026-12-26 09:00", babyID: UUID(), timeZone: tz)
    }
  }
}
