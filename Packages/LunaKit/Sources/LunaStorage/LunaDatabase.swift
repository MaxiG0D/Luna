import Foundation
import GRDB
import SQLiteData

public enum LunaEnvironment {
  public static let cloudKitContainerID = "iCloud.com.maxgariepy.luna"

  #if os(macOS)
  public static let appGroupID = "NZN9M2VV5J.group.com.maxgariepy.luna"
  #else
  public static let appGroupID = "group.com.maxgariepy.luna"
  #endif

  public static var sharedDefaults: UserDefaults {
    UserDefaults(suiteName: appGroupID) ?? .standard
  }

  public static var appGroupContainerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
  }

  public static var databaseURL: URL {
    let baseDir: URL
    if let groupURL = appGroupContainerURL {
      baseDir = groupURL.appendingPathComponent("Luna", isDirectory: true)
    } else {
      let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory
      baseDir = appSupport.appendingPathComponent("Luna", isDirectory: true)
    }
    try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
    return baseDir.appendingPathComponent("luna.sqlite")
  }
}

public enum LunaDatabase {
  public static func makeDatabase(
    inMemory: Bool = false,
    url: URL? = nil,
    attachMetadata: Bool = true,
    containerIdentifier: String = LunaEnvironment.cloudKitContainerID
  ) throws -> any DatabaseWriter {
    var configuration = Configuration()
    configuration.foreignKeysEnabled = true
    configuration.busyMode = .timeout(5.0)
    configuration.prepareDatabase { db in
      if attachMetadata {
        try db.attachMetadatabase(containerIdentifier: containerIdentifier)
      }
    }

    let writer: any DatabaseWriter
    if inMemory {
      writer = try DatabaseQueue(configuration: configuration)
    } else {
      let targetURL = url ?? LunaEnvironment.databaseURL
      try FileManager.default.createDirectory(
        at: targetURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      writer = try DatabasePool(path: targetURL.path(percentEncoded: false), configuration: configuration)
    }

    try migrate(writer)
    return writer
  }

  public static func makeReadOnlyReader(url: URL? = nil) throws -> any DatabaseReader {
    let targetURL = url ?? LunaEnvironment.databaseURL
    guard FileManager.default.fileExists(atPath: targetURL.path(percentEncoded: false)) else {
      return try makeDatabase(inMemory: true, attachMetadata: false)
    }
    var configuration = Configuration()
    configuration.readonly = true
    configuration.foreignKeysEnabled = true
    configuration.busyMode = .timeout(5.0)
    return try DatabasePool(path: targetURL.path(percentEncoded: false), configuration: configuration)
  }

  public static func migrate(_ writer: any DatabaseWriter) throws {
    var migrator = DatabaseMigrator()
    migrator.registerMigration("v1_initial") { db in
      try #sql(
        """
        CREATE TABLE "babyProfiles" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "birthDate" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '2026-07-15T12:00:00Z',
          "targetNapCount" INTEGER,
          "bedtimeMinutesFromMidnight" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1170,
          "capLastNapMinutes" INTEGER,
          "sweetSpotOffsetMinutes" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "customWakeWindowCSV" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "reminderLeadMinutes" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 15,
          "updatedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (datetime('now'))
        ) STRICT
        """
      ).execute(db)

      try #sql(
        """
        CREATE TABLE "sleepSessions" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "babyID" TEXT NOT NULL REFERENCES "babyProfiles"("id") ON DELETE CASCADE,
          "startDate" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (datetime('now')),
          "endDate" TEXT,
          "kindRaw" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'nap',
          "wakeTagsCSV" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "notes" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "updatedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (datetime('now'))
        ) STRICT
        """
      ).execute(db)

      try #sql(
        """
        CREATE INDEX IF NOT EXISTS "idx_sleepSessions_babyID" ON "sleepSessions"("babyID")
        """
      ).execute(db)

      try #sql(
        """
        CREATE INDEX IF NOT EXISTS "idx_sleepSessions_startDate" ON "sleepSessions"("startDate")
        """
      ).execute(db)
    }

    try migrator.migrate(writer)
  }
}
