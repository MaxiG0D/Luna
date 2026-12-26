import Foundation

public struct HuckleberryImportResult: Sendable, Equatable {
  public let parsedSleepRows: Int
  public let newSessions: [SleepSessionData]
  public let skippedDuplicates: Int
  public let skippedNonSleepRows: Int

  public init(
    parsedSleepRows: Int,
    newSessions: [SleepSessionData],
    skippedDuplicates: Int,
    skippedNonSleepRows: Int
  ) {
    self.parsedSleepRows = parsedSleepRows
    self.newSessions = newSessions
    self.skippedDuplicates = skippedDuplicates
    self.skippedNonSleepRows = skippedNonSleepRows
  }
}

public enum HuckleberryCSVImporter {
  public enum ImportError: Error, LocalizedError, Equatable {
    case emptyFile
    case missingRequiredColumns([String])

    public var errorDescription: String? {
      switch self {
      case .emptyFile:
        return "The CSV file appears to be empty."
      case .missingRequiredColumns(let cols):
        return "Missing required Huckleberry columns: \(cols.joined(separator: ", "))."
      }
    }
  }

  public static func parse(
    csvString: String,
    babyID: UUID,
    existingSessions: [SleepSessionData] = [],
    timeZone: TimeZone = .current
  ) throws -> HuckleberryImportResult {
    let cleaned = csvString.replacingOccurrences(of: "\u{FEFF}", with: "")
    let rows = tokenizeCSV(cleaned)
    guard let headerRow = rows.first else {
      throw ImportError.emptyFile
    }

    let headerMap: [String: Int] = Dictionary(
      uniqueKeysWithValues: headerRow.enumerated().map { idx, name in
        (name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), idx)
      }
    )

    let required = ["type", "start", "end"]
    let missing = required.filter { headerMap[$0] == nil }
    guard missing.isEmpty else {
      throw ImportError.missingRequiredColumns(missing)
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone

    let formatters = makeDateFormatters(timeZone: timeZone)
    let isoWithFrac = ISO8601DateFormatter()
    isoWithFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let isoStandard = ISO8601DateFormatter()

    let typeIdx = headerMap["type"]!
    let startIdx = headerMap["start"]!
    let endIdx = headerMap["end"]!
    let startCondIdx = headerMap["start condition"]
    let startLocIdx = headerMap["start location"]
    let endCondIdx = headerMap["end condition"]
    let notesIdx = headerMap["notes"]

    var parsedCount = 0
    var skippedNonSleep = 0
    var skippedDuplicates = 0
    var newSessions: [SleepSessionData] = []
    var seenExisting = existingSessions

    for row in rows.dropFirst() {
      guard !row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
        continue
      }
      let typeValue = value(at: typeIdx, in: row).lowercased()
      guard typeValue == "sleep" else {
        skippedNonSleep += 1
        continue
      }

      let startRaw = value(at: startIdx, in: row)
      let endRaw = value(at: endIdx, in: row)
      guard let startDate = parseDate(startRaw, formatters: formatters, isoWithFrac: isoWithFrac, isoStandard: isoStandard) else {
        continue
      }
      let endDate = endRaw.isEmpty
        ? nil
        : parseDate(endRaw, formatters: formatters, isoWithFrac: isoWithFrac, isoStandard: isoStandard)

      if let endDate, endDate < startDate {
        continue
      }

      parsedCount += 1

      let isDuplicate = seenExisting.contains { existing in
        let startMatches = abs(existing.startDate.timeIntervalSince(startDate)) < 60
        switch (existing.endDate, endDate) {
        case (let a?, let b?):
          return startMatches && abs(a.timeIntervalSince(b)) < 60
        case (nil, nil):
          return startMatches
        default:
          return false
        }
      }

      if isDuplicate {
        skippedDuplicates += 1
        continue
      }

      let startCond = startCondIdx.map { value(at: $0, in: row) } ?? ""
      let startLoc = startLocIdx.map { value(at: $0, in: row) } ?? ""
      let endCond = endCondIdx.map { value(at: $0, in: row) } ?? ""
      let rawNotes = notesIdx.map { value(at: $0, in: row) } ?? ""

      let kind = classifySleepKind(startDate: startDate, endDate: endDate, calendar: calendar)
      let tags = extractTags(from: [startCond, startLoc, endCond, rawNotes].joined(separator: " "))

      var noteParts: [String] = []
      if !startCond.isEmpty { noteParts.append("Start: \(startCond)") }
      if !startLoc.isEmpty { noteParts.append("Location: \(startLoc)") }
      if !endCond.isEmpty { noteParts.append("End: \(endCond)") }
      if !rawNotes.isEmpty { noteParts.append(rawNotes) }

      let session = SleepSessionData(
        id: UUID(),
        babyID: babyID,
        startDate: startDate,
        endDate: endDate,
        kind: kind,
        wakeTags: tags,
        notes: noteParts.joined(separator: " · ")
      )
      newSessions.append(session)
      seenExisting.append(session)
    }

    return HuckleberryImportResult(
      parsedSleepRows: parsedCount,
      newSessions: newSessions,
      skippedDuplicates: skippedDuplicates,
      skippedNonSleepRows: skippedNonSleep
    )
  }

  public static func exportCSV(
    sessions: [SleepSessionData],
    timeZone: TimeZone = .current
  ) -> String {
    let df = DateFormatter()
    df.locale = Locale(identifier: "en_US_POSIX")
    df.timeZone = timeZone
    df.dateFormat = "yyyy-MM-dd HH:mm"

    var lines: [String] = [
      "Type,Start,End,Duration,Start Condition,Start Location,End Condition,Notes"
    ]
    for session in sessions.sorted(by: { $0.startDate < $1.startDate }) {
      let start = df.string(from: session.startDate)
      let end = session.endDate.map { df.string(from: $0) } ?? ""
      let dur: String
      if let endDate = session.endDate {
        let totalMin = max(0, Int(endDate.timeIntervalSince(session.startDate) / 60))
        dur = String(format: "%02d:%02d", totalMin / 60, totalMin % 60)
      } else {
        dur = ""
      }
      let tags = session.wakeTags.map(\.displayName).joined(separator: ", ")
      let fields = ["Sleep", start, end, dur, tags, "", "", session.notes]
      lines.append(fields.map(csvEscape).joined(separator: ","))
    }
    return lines.joined(separator: "\n") + "\n"
  }

  /// RFC-4180 CSV parser supporting quoted fields, escaped quotes (`""`), CRLF/LF, and embedded newlines.
  public static func tokenizeCSV(_ input: String) -> [[String]] {
    var rows: [[String]] = []
    var currentRow: [String] = []
    var currentField = ""
    var inQuotes = false

    let chars = Array(input)
    var i = 0
    while i < chars.count {
      let c = chars[i]
      if inQuotes {
        if c == "\"" {
          if i + 1 < chars.count && chars[i + 1] == "\"" {
            currentField.append("\"")
            i += 2
            continue
          } else {
            inQuotes = false
          }
        } else {
          currentField.append(c)
        }
      } else {
        if c == "\"" {
          inQuotes = true
        } else if c == "," {
          currentRow.append(currentField)
          currentField = ""
        } else if c == "\r" {
          currentRow.append(currentField)
          currentField = ""
          rows.append(currentRow)
          currentRow = []
          if i + 1 < chars.count && chars[i + 1] == "\n" {
            i += 2
            continue
          }
        } else if c == "\n" {
          currentRow.append(currentField)
          currentField = ""
          rows.append(currentRow)
          currentRow = []
        } else {
          currentField.append(c)
        }
      }
      i += 1
    }

    if !currentField.isEmpty || !currentRow.isEmpty {
      currentRow.append(currentField)
      rows.append(currentRow)
    }
    return rows
  }

  private static func csvEscape(_ value: String) -> String {
    if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
      return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    return value
  }

  private static func value(at index: Int, in row: [String]) -> String {
    guard index < row.count else { return "" }
    return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func classifySleepKind(startDate: Date, endDate: Date?, calendar: Calendar) -> SleepKind {
    let comps = calendar.dateComponents([.hour, .minute], from: startDate)
    let minutes = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    if minutes >= 18 * 60 + 30 || minutes < 6 * 60 {
      return .night
    }
    if let endDate {
      if !calendar.isDate(startDate, inSameDayAs: endDate) {
        return .night
      }
      if endDate.timeIntervalSince(startDate) >= 3.5 * 3600 {
        return .night
      }
    }
    return .nap
  }

  private static func extractTags(from text: String) -> [WakeTag] {
    let lower = text.lowercased()
    var tags: [WakeTag] = []
    if lower.contains("nurs") || lower.contains("fed") || lower.contains("feed") || lower.contains("bottle") {
      tags.append(.fed)
    }
    if lower.contains("roll") { tags.append(.rolled) }
    if lower.contains("pacif") || lower.contains("bink") || lower.contains("paci") { tags.append(.pacifier) }
    if lower.contains("rock") || lower.contains("bounce") { tags.append(.rocked) }
    if lower.contains("crib") || lower.contains("bassinet") { tags.append(.crib) }
    if lower.contains("contact") || lower.contains("held") || lower.contains("carrier") || lower.contains("arm") {
      tags.append(.contact)
    }
    if lower.contains("stroller") || lower.contains("pram") || lower.contains("car") {
      tags.append(.stroller)
    }
    return tags
  }

  private static func makeDateFormatters(timeZone: TimeZone) -> [DateFormatter] {
    let formats = [
      "yyyy-MM-dd HH:mm:ss",
      "yyyy-MM-dd HH:mm",
      "yy/MM/dd HH:mm:ss",
      "yy/MM/dd HH:mm",
      "yyyy/MM/dd HH:mm",
      "MM/dd/yyyy HH:mm:ss",
      "MM/dd/yyyy HH:mm",
      "M/d/yy H:mm",
      "M/d/yy h:mm a",
      "yyyy-MM-dd h:mm a",
    ]
    return formats.map { fmt in
      let df = DateFormatter()
      df.locale = Locale(identifier: "en_US_POSIX")
      df.timeZone = timeZone
      df.dateFormat = fmt
      return df
    }
  }

  private static func parseDate(
    _ raw: String,
    formatters: [DateFormatter],
    isoWithFrac: ISO8601DateFormatter,
    isoStandard: ISO8601DateFormatter
  ) -> Date? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if let d = isoWithFrac.date(from: trimmed) ?? isoStandard.date(from: trimmed) {
      return d
    }
    for df in formatters {
      if let d = df.date(from: trimmed) {
        return d
      }
    }
    return nil
  }
}
