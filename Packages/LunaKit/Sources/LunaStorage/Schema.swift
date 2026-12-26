import Foundation
import LunaCore
import SQLiteData

@Table("babyProfiles")
nonisolated public struct BabyProfile: Identifiable, Hashable, Sendable {
  public let id: UUID
  public var name: String = ""
  public var birthDate: Date = Date()
  public var targetNapCount: Int?
  public var bedtimeMinutesFromMidnight: Int = 19 * 60 + 30
  public var capLastNapMinutes: Int? = 45
  public var sweetSpotOffsetMinutes: Int = 0
  public var customWakeWindowCSV: String = ""
  public var reminderLeadMinutes: Int = 15
  public var updatedAt: Date = Date()

  public init(
    id: UUID = UUID(),
    name: String = "",
    birthDate: Date = Date(),
    targetNapCount: Int? = nil,
    bedtimeMinutesFromMidnight: Int = 19 * 60 + 30,
    capLastNapMinutes: Int? = 45,
    sweetSpotOffsetMinutes: Int = 0,
    customWakeWindowCSV: String = "",
    reminderLeadMinutes: Int = 15,
    updatedAt: Date = Date()
  ) {
    self.id = id
    self.name = name
    self.birthDate = birthDate
    self.targetNapCount = targetNapCount
    self.bedtimeMinutesFromMidnight = bedtimeMinutesFromMidnight
    self.capLastNapMinutes = capLastNapMinutes
    self.sweetSpotOffsetMinutes = sweetSpotOffsetMinutes
    self.customWakeWindowCSV = customWakeWindowCSV
    self.reminderLeadMinutes = reminderLeadMinutes
    self.updatedAt = updatedAt
  }

  public init(from data: BabyProfileData, updatedAt: Date = .now) {
    self.init(
      id: data.id,
      name: data.name,
      birthDate: data.birthDate,
      targetNapCount: data.targetNapCount,
      bedtimeMinutesFromMidnight: data.bedtimeMinutesFromMidnight,
      capLastNapMinutes: data.capLastNapMinutes,
      sweetSpotOffsetMinutes: data.sweetSpotOffsetMinutes,
      customWakeWindowCSV: SleepFormatting.encodeIntArray(data.customWakeWindowMinutes),
      reminderLeadMinutes: data.reminderLeadMinutes,
      updatedAt: updatedAt
    )
  }

  public func toCore() -> BabyProfileData {
    BabyProfileData(
      id: id,
      name: name,
      birthDate: birthDate,
      targetNapCount: targetNapCount,
      bedtimeMinutesFromMidnight: bedtimeMinutesFromMidnight,
      capLastNapMinutes: capLastNapMinutes,
      sweetSpotOffsetMinutes: sweetSpotOffsetMinutes,
      customWakeWindowMinutes: SleepFormatting.decodeIntArray(csv: customWakeWindowCSV),
      reminderLeadMinutes: reminderLeadMinutes
    )
  }
}

@Table("sleepSessions")
nonisolated public struct SleepSession: Identifiable, Hashable, Sendable {
  public let id: UUID
  @Column(lazyInitializable: false)
  public var babyID: BabyProfile.ID
  public var startDate: Date = Date()
  public var endDate: Date?
  public var kindRaw: String = SleepKind.nap.rawValue
  public var wakeTagsCSV: String = ""
  public var notes: String = ""
  public var updatedAt: Date = Date()

  public init(
    id: UUID = UUID(),
    babyID: BabyProfile.ID,
    startDate: Date = Date(),
    endDate: Date? = nil,
    kindRaw: String = SleepKind.nap.rawValue,
    wakeTagsCSV: String = "",
    notes: String = "",
    updatedAt: Date = Date()
  ) {
    self.id = id
    self.babyID = babyID
    self.startDate = startDate
    self.endDate = endDate
    self.kindRaw = kindRaw
    self.wakeTagsCSV = wakeTagsCSV
    self.notes = notes
    self.updatedAt = updatedAt
  }

  public init(from data: SleepSessionData, updatedAt: Date = .now) {
    self.init(
      id: data.id,
      babyID: data.babyID,
      startDate: data.startDate,
      endDate: data.endDate,
      kindRaw: data.kind.rawValue,
      wakeTagsCSV: SleepFormatting.encodeWakeTags(data.wakeTags),
      notes: data.notes,
      updatedAt: updatedAt
    )
  }

  public var kind: SleepKind {
    get { SleepKind(rawValue: kindRaw) ?? .nap }
    set { kindRaw = newValue.rawValue }
  }

  public var wakeTags: [WakeTag] {
    get { SleepFormatting.decodeWakeTags(csv: wakeTagsCSV) }
    set { wakeTagsCSV = SleepFormatting.encodeWakeTags(newValue) }
  }

  public var isActive: Bool { endDate == nil }

  public func toCore() -> SleepSessionData {
    SleepSessionData(
      id: id,
      babyID: babyID,
      startDate: startDate,
      endDate: endDate,
      kind: kind,
      wakeTags: wakeTags,
      notes: notes
    )
  }
}
