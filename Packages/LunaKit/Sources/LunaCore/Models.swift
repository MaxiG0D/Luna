import Foundation

public enum SleepKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
  case nap
  case night

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .nap: "Nap"
    case .night: "Night"
    }
  }
}

public enum WakeTag: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
  case fed
  case rolled
  case pacifier
  case rocked
  case settledFast
  case crib
  case contact
  case stroller

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .fed: "Fed"
    case .rolled: "Rolled"
    case .pacifier: "Pacifier"
    case .rocked: "Rocked"
    case .settledFast: "Settled fast"
    case .crib: "Crib"
    case .contact: "Contact"
    case .stroller: "Stroller"
    }
  }

  public var systemImage: String {
    switch self {
    case .fed: "drop.fill"
    case .rolled: "arrow.triangle.2.circlepath"
    case .pacifier: "mouth"
    case .rocked: "waveform.path"
    case .settledFast: "checkmark.circle"
    case .crib: "bed.double"
    case .contact: "figure.and.child.holdinghands"
    case .stroller: "figure.walk"
    }
  }
}

public struct BabyProfileData: Identifiable, Codable, Sendable, Equatable, Hashable {
  public var id: UUID
  public var name: String
  public var birthDate: Date
  /// `nil` = automatic by age; otherwise `1...5`.
  public var targetNapCount: Int?
  /// Default 19 * 60 + 30 (7:30 PM).
  public var bedtimeMinutesFromMidnight: Int
  /// Optional cap for the final nap of the day (default 45 min).
  public var capLastNapMinutes: Int?
  /// Quick manual sleep window adjustment in minutes (`-30...30`).
  public var sweetSpotOffsetMinutes: Int
  /// Optional manual wake windows (length = napCount + 1), in minutes.
  public var customWakeWindowMinutes: [Int]?
  /// Minutes before sleep window window start to fire a local notification (`0` = off).
  public var reminderLeadMinutes: Int

  public init(
    id: UUID = UUID(),
    name: String,
    birthDate: Date,
    targetNapCount: Int? = nil,
    bedtimeMinutesFromMidnight: Int = 19 * 60 + 30,
    capLastNapMinutes: Int? = 45,
    sweetSpotOffsetMinutes: Int = 0,
    customWakeWindowMinutes: [Int]? = nil,
    reminderLeadMinutes: Int = 15
  ) {
    self.id = id
    self.name = name
    self.birthDate = birthDate
    self.targetNapCount = targetNapCount
    self.bedtimeMinutesFromMidnight = bedtimeMinutesFromMidnight
    self.capLastNapMinutes = capLastNapMinutes
    self.sweetSpotOffsetMinutes = sweetSpotOffsetMinutes
    self.customWakeWindowMinutes = customWakeWindowMinutes
    self.reminderLeadMinutes = reminderLeadMinutes
  }

  public func ageComponents(asOf date: Date, calendar: Calendar = .current) -> (months: Int, weeks: Int) {
    let comps = calendar.dateComponents([.month, .day], from: birthDate, to: date)
    let months = max(0, comps.month ?? 0)
    let days = max(0, comps.day ?? 0)
    return (months, days / 7)
  }

  public func ageInMonths(asOf date: Date, calendar: Calendar = .current) -> Int {
    ageComponents(asOf: date, calendar: calendar).months
  }

  public func formattedAge(asOf date: Date, calendar: Calendar = .current) -> String {
    let (months, weeks) = ageComponents(asOf: date, calendar: calendar)
    if weeks > 0 && months < 12 {
      return "\(months)m \(weeks)w"
    }
    return "\(months)m"
  }
}

public struct SleepSessionData: Identifiable, Codable, Sendable, Equatable, Hashable {
  public var id: UUID
  public var babyID: UUID
  public var startDate: Date
  /// `nil` means an active live sleep session currently running.
  public var endDate: Date?
  public var kind: SleepKind
  public var wakeTags: [WakeTag]
  public var notes: String

  public init(
    id: UUID = UUID(),
    babyID: UUID,
    startDate: Date,
    endDate: Date? = nil,
    kind: SleepKind,
    wakeTags: [WakeTag] = [],
    notes: String = ""
  ) {
    self.id = id
    self.babyID = babyID
    self.startDate = startDate
    self.endDate = endDate
    self.kind = kind
    self.wakeTags = wakeTags
    self.notes = notes
  }

  public var isActive: Bool { endDate == nil }

  public func duration(asOf now: Date = .now) -> TimeInterval {
    max(0, (endDate ?? now).timeIntervalSince(startDate))
  }

  public func durationMinutes(asOf now: Date = .now) -> Int {
    Int(duration(asOf: now) / 60)
  }
}

public enum SleepFormatting {
  public static func duration(minutes: Int) -> String {
    let clamped = max(0, minutes)
    let h = clamped / 60
    let m = clamped % 60
    if h == 0 {
      return "\(m)m"
    } else if m == 0 {
      return "\(h)h"
    } else {
      return "\(h)h \(String(format: "%02d", m))m"
    }
  }

  public static func duration(interval: TimeInterval) -> String {
    duration(minutes: Int(max(0, interval) / 60))
  }

  public static func elapsedClock(interval: TimeInterval) -> String {
    let total = max(0, Int(interval))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
      return String(format: "%d:%02d:%02d", h, m, s)
    }
    return String(format: "%02d:%02d", m, s)
  }

  public static func uses24HourClock(locale: Locale = .current) -> Bool {
    let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
    return !format.contains("a")
  }

  public static func compactTime(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
    let comps = calendar.dateComponents([.hour, .minute], from: date)
    let hour24 = comps.hour ?? 0
    let minute = comps.minute ?? 0
    if uses24HourClock(locale: locale) {
      return String(format: "%02d:%02d", hour24, minute)
    }
    let suffix = hour24 >= 12 ? "p" : "a"
    let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
    return "\(hour12):\(String(format: "%02d", minute))\(suffix)"
  }

  public static func shortTime(_ date: Date, locale: Locale = .current) -> String {
    date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
  }

  public static func minutesFromMidnight(_ date: Date, calendar: Calendar = .current) -> Int {
    let comps = calendar.dateComponents([.hour, .minute], from: date)
    return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
  }

  public static func formatMinutesFromMidnight(_ minutes: Int, locale: Locale = .current) -> String {
    let wrapped = ((minutes % 1440) + 1440) % 1440
    let h24 = wrapped / 60
    let m = wrapped % 60
    if uses24HourClock(locale: locale) {
      return String(format: "%02d:%02d", h24, m)
    }
    let period = h24 >= 12 ? "PM" : "AM"
    let h12 = h24 % 12 == 0 ? 12 : h24 % 12
    return "\(h12):\(String(format: "%02d", m)) \(period)"
  }

  public static func decodeWakeTags(csv: String) -> [WakeTag] {
    csv
      .split(separator: ",")
      .compactMap { WakeTag(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
  }

  public static func encodeWakeTags(_ tags: [WakeTag]) -> String {
    var seen = Set<WakeTag>()
    return tags
      .filter { seen.insert($0).inserted }
      .map(\.rawValue)
      .joined(separator: ",")
  }

  public static func decodeIntArray(csv: String) -> [Int]? {
    let trimmed = csv.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let values = trimmed.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    return values.isEmpty ? nil : values
  }

  public static func encodeIntArray(_ values: [Int]?) -> String {
    guard let values, !values.isEmpty else { return "" }
    return values.map(String.init).joined(separator: ",")
  }
}
