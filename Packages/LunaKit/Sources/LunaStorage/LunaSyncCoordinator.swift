import CloudKit
import Dependencies
import Foundation
import GRDB
import LunaCore
import OSLog
import SQLiteData

public struct LunaSnapshot: Sendable, Equatable {
  public let baby: BabyProfileData?
  public let activeSession: SleepSessionData?
  public let prediction: SleepWindowPrediction?
  public let recentReport: NightWakingReport?

  public init(
    baby: BabyProfileData?,
    activeSession: SleepSessionData?,
    prediction: SleepWindowPrediction?,
    recentReport: NightWakingReport?
  ) {
    self.baby = baby
    self.activeSession = activeSession
    self.prediction = prediction
    self.recentReport = recentReport
  }
}

public final class LunaSyncController: @unchecked Sendable {
  public let database: any DatabaseWriter
  public let syncEngine: SyncEngine?
  public let isCloudSyncAvailable: Bool
  private let logger = Logger(subsystem: "com.maxgariepy.luna", category: "Sync")

  public init(
    database: any DatabaseWriter,
    enableCloudSync: Bool = true,
    delegate: (any SyncEngineDelegate)? = nil
  ) {
    self.database = database

    if enableCloudSync {
      do {
        // Guard against unsigned simulator/local runs lacking iCloud entitlements.
        let engine = try SyncEngine(
          for: database,
          tables: BabyProfile.self,
          SleepSession.self,
          containerIdentifier: LunaEnvironment.cloudKitContainerID,
          defaultZone: CKRecordZone(zoneName: "com.maxgariepy.luna.zone"),
          startImmediately: true,
          delegate: delegate,
          logger: Logger(subsystem: "com.maxgariepy.luna", category: "CloudKit")
        )
        self.syncEngine = engine
        self.isCloudSyncAvailable = true
      } catch {
        logger.warning("CloudKit SyncEngine unavailable, running local-only SQLite: \(error.localizedDescription)")
        self.syncEngine = nil
        self.isCloudSyncAvailable = false
      }
    } else {
      self.syncEngine = nil
      self.isCloudSyncAvailable = false
    }
  }

  public func share(baby: BabyProfile) async throws -> SharedRecord {
    guard let syncEngine else {
      throw SyncUnavailableError()
    }
    try await syncEngine.sendChanges()
    let title = baby.name.isEmpty ? "Baby Sleep" : "\(baby.name)'s Sleep"
    return try await syncEngine.share(record: baby) { share in
      share[CKShare.SystemFieldKey.title] = title
    }
  }

  public func acceptShare(metadata: CKShare.Metadata) async throws {
    guard let syncEngine else {
      throw SyncUnavailableError()
    }
    try await syncEngine.acceptShare(metadata: metadata)
  }

  public func syncNow() async {
    guard let syncEngine else { return }
    try? await syncEngine.syncChanges()
  }

  public struct SyncUnavailableError: LocalizedError {
    public var errorDescription: String? {
      "iCloud sync is not active in this build. Sign in to iCloud and run with CloudKit entitlements enabled."
    }
  }
}

public enum SleepRepository {
  public static func fetchSnapshot(
    from reader: any DatabaseReader,
    now: Date = .now,
    calendar: Calendar = .current
  ) throws -> LunaSnapshot {
    try reader.read { db in
      let babyRow = try BabyProfile.order { $0.updatedAt.asc() }.fetchOne(db)
      guard let babyRow else {
        return LunaSnapshot(baby: nil, activeSession: nil, prediction: nil, recentReport: nil)
      }
      let baby = babyRow.toCore()
      let sessions = try SleepSession
        .where { $0.babyID.eq(baby.id) }
        .order { $0.startDate.asc() }
        .fetchAll(db)
        .map { $0.toCore() }

      let active = sessions.last(where: { $0.isActive })
      let prediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: now, calendar: calendar)
      let report = NightWakeAnalyzer.analyze(sessions: sessions, rangeDays: 7, endingAt: now, calendar: calendar)
      return LunaSnapshot(baby: baby, activeSession: active, prediction: prediction, recentReport: report)
    }
  }

  public static func saveBabyProfile(
    _ data: BabyProfileData,
    in writer: any DatabaseWriter,
    now: Date = .now
  ) throws {
    let record = BabyProfile(from: data, updatedAt: now)
    try writer.write { db in
      try BabyProfile.upsert { record }.execute(db)
    }
  }

  @discardableResult
  public static func startSleep(
    babyID: UUID,
    kind: SleepKind,
    at startDate: Date = .now,
    wakeTags: [WakeTag] = [],
    in writer: any DatabaseWriter
  ) throws -> SleepSessionData {
    // End any dangling open session cleanly before starting a new one.
    let session = SleepSessionData(
      id: UUID(),
      babyID: babyID,
      startDate: startDate,
      endDate: nil,
      kind: kind,
      wakeTags: wakeTags,
      notes: ""
    )
    try writer.write { db in
      let existingOpen = try SleepSession
        .where { $0.babyID.eq(babyID) && $0.endDate.is(nil) }
        .fetchAll(db)
      for var open in existingOpen {
        open.endDate = max(open.startDate, startDate)
        open.updatedAt = startDate
        try SleepSession.upsert { open }.execute(db)
      }
      try SleepSession.insert { SleepSession(from: session, updatedAt: startDate) }.execute(db)
    }
    return session
  }

  @discardableResult
  public static func endActiveSleep(
    babyID: UUID,
    at endDate: Date = .now,
    wakeTags: [WakeTag]? = nil,
    in writer: any DatabaseWriter
  ) throws -> SleepSessionData? {
    try writer.write { db in
      let fetchedActive = try SleepSession
        .where { $0.babyID.eq(babyID) && $0.endDate.is(nil) }
        .order { $0.startDate.desc() }
        .fetchOne(db)
      guard var active = fetchedActive else {
        return nil
      }
      active.endDate = max(active.startDate.addingTimeInterval(60), endDate)
      if let wakeTags {
        active.wakeTags = wakeTags
      }
      active.updatedAt = endDate
      try SleepSession.upsert { active }.execute(db)
      return active.toCore()
    }
  }

  public static func saveSession(
    _ data: SleepSessionData,
    in writer: any DatabaseWriter,
    now: Date = .now
  ) throws {
    let record = SleepSession(from: data, updatedAt: now)
    try writer.write { db in
      try SleepSession.upsert { record }.execute(db)
    }
  }

  public static func deleteSession(
    id: UUID,
    in writer: any DatabaseWriter
  ) throws {
    try writer.write { db in
      try SleepSession.where { $0.id.eq(id) }.delete().execute(db)
    }
  }

  public static func insertSessions(
    _ sessions: [SleepSessionData],
    in writer: any DatabaseWriter,
    now: Date = .now
  ) throws {
    guard !sessions.isEmpty else { return }
    try writer.write { db in
      for item in sessions {
        try SleepSession.upsert { SleepSession(from: item, updatedAt: now) }.execute(db)
      }
    }
  }

  public static func fetchAllSessions(
    babyID: UUID,
    from reader: any DatabaseReader
  ) throws -> [SleepSessionData] {
    try reader.read { db in
      try SleepSession
        .where { $0.babyID.eq(babyID) }
        .order { $0.startDate.asc() }
        .fetchAll(db)
        .map { $0.toCore() }
    }
  }

  public static func fetchPrimaryBaby(from reader: any DatabaseReader) throws -> BabyProfile? {
    try reader.read { db in
      try BabyProfile.order { $0.updatedAt.asc() }.fetchOne(db)
    }
  }

  public static func importHuckleberryCSV(
    data: Data,
    babyID: UUID,
    in writer: any DatabaseWriter,
    timeZone: TimeZone = .current
  ) throws -> HuckleberryImportResult {
    let text = String(data: data, encoding: .utf8)
      ?? String(data: data, encoding: .isoLatin1)
      ?? ""
    let existing = try fetchAllSessions(babyID: babyID, from: writer)
    let result = try HuckleberryCSVImporter.parse(
      csvString: text,
      babyID: babyID,
      existingSessions: existing,
      timeZone: timeZone
    )
    try insertSessions(result.newSessions, in: writer)
    return result
  }
}

public func makeLunaNotificationName() -> Notification.Name {
  Notification.Name("com.maxgariepy.luna.dataChanged")
}
