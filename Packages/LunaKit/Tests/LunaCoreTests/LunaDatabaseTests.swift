import Foundation
import LunaCore
import LunaStorage
import Testing

@Suite("LunaDatabase Tests")
struct LunaDatabaseTests {
  @Test("Migrates schema, saves profile, starts/ends sleep, and cascades delete")
  func fullCRUDLifecycle() throws {
    let db = try LunaDatabase.makeDatabase(inMemory: true, attachMetadata: false)
    let profile = BabyProfileData(
      name: "Luna",
      birthDate: Date().addingTimeInterval(-150 * 86400),
      targetNapCount: 3
    )
    try SleepRepository.saveBabyProfile(profile, in: db)

    let fetchedBaby = try SleepRepository.fetchPrimaryBaby(from: db)
    #expect(fetchedBaby?.name == "Luna")
    #expect(fetchedBaby?.targetNapCount == 3)

    let t0 = Date().addingTimeInterval(-3600)
    let started = try SleepRepository.startSleep(babyID: profile.id, kind: .nap, at: t0, in: db)
    #expect(started.isActive == true)

    let midSnap = try SleepRepository.fetchSnapshot(from: db, now: t0.addingTimeInterval(1800))
    #expect(midSnap.activeSession?.id == started.id)
    #expect(midSnap.prediction?.isActiveSleep == true)

    let ended = try SleepRepository.endActiveSleep(
      babyID: profile.id,
      at: t0.addingTimeInterval(3600),
      wakeTags: [.crib, .settledFast],
      in: db
    )
    #expect(ended?.isActive == false)
    #expect(ended?.wakeTags == [.crib, .settledFast])

    let afterSessions = try SleepRepository.fetchAllSessions(babyID: profile.id, from: db)
    #expect(afterSessions.count == 1)

    try SleepRepository.deleteSession(id: started.id, in: db)
    #expect(try SleepRepository.fetchAllSessions(babyID: profile.id, from: db).isEmpty)
  }

  @Test("fetchPrimaryBaby and fetchSnapshot pick profile with more sessions over older empty profile")
  func primaryBabySelectionPrefersSessions() throws {
    let db = try LunaDatabase.makeDatabase(inMemory: true, attachMetadata: false)
    let olderEmpty = BabyProfileData(
      name: "Stub",
      birthDate: Date().addingTimeInterval(-150 * 86400),
      targetNapCount: 3
    )
    let realBaby = BabyProfileData(
      name: "Real",
      birthDate: Date().addingTimeInterval(-150 * 86400),
      targetNapCount: 3
    )
    let olderDate = Date().addingTimeInterval(-86400)
    try SleepRepository.saveBabyProfile(olderEmpty, in: db, now: olderDate)
    try SleepRepository.saveBabyProfile(realBaby, in: db, now: Date())

    let t0 = Date().addingTimeInterval(-3600)
    try SleepRepository.saveSession(
      SleepSessionData(babyID: realBaby.id, startDate: t0, endDate: t0.addingTimeInterval(1800), kind: .nap),
      in: db
    )

    let fetchedBaby = try SleepRepository.fetchPrimaryBaby(from: db)
    #expect(fetchedBaby?.id == realBaby.id)
    let snapshot = try SleepRepository.fetchSnapshot(from: db, now: t0.addingTimeInterval(3600))
    #expect(snapshot.baby?.id == realBaby.id)
  }

  @Test("endActiveSleep closes multiple concurrent open sessions without pushing endDate 60s into future")
  func endActiveSleepClosesAllOpenSessionsWithoutFutureEnd() throws {
    let db = try LunaDatabase.makeDatabase(inMemory: true, attachMetadata: false)
    let profile = BabyProfileData(
      name: "Luna",
      birthDate: Date().addingTimeInterval(-150 * 86400),
      targetNapCount: 3
    )
    try SleepRepository.saveBabyProfile(profile, in: db)

    let t0 = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) - 120)
    let first = SleepSessionData(babyID: profile.id, startDate: t0, endDate: nil, kind: .nap)
    let second = SleepSessionData(babyID: profile.id, startDate: t0.addingTimeInterval(110), endDate: nil, kind: .nap)
    try SleepRepository.saveSession(first, in: db)
    try SleepRepository.saveSession(second, in: db)

    let endTime = t0.addingTimeInterval(120) // 10s after `second` started
    let closed = try SleepRepository.endActiveSleep(babyID: profile.id, at: endTime, in: db)
    #expect(closed?.id == second.id)
    #expect(closed?.endDate == endTime)

    let all = try SleepRepository.fetchAllSessions(babyID: profile.id, from: db)
    #expect(all.count == 2)
    #expect(all.allSatisfy { !$0.isActive })
    #expect(all.first(where: { $0.id == first.id })?.endDate == endTime)
    #expect(all.first(where: { $0.id == second.id })?.endDate == endTime)
  }

  @Test("observeChanges emits when a sleep session is inserted and ended")
  func observeChangesEmitsOnSessionMutations() async throws {
    let db = try LunaDatabase.makeDatabase(inMemory: true, attachMetadata: false)
    let profile = BabyProfileData(
      name: "Luna",
      birthDate: Date().addingTimeInterval(-150 * 86400),
      targetNapCount: 3
    )
    try SleepRepository.saveBabyProfile(profile, in: db)

    let counter = ChangeCounter()
    let cancellable = SleepRepository.observeChanges(in: db) {
      counter.increment()
    }
    defer { cancellable.cancel() }

    try await counter.wait(forAtLeast: 1)

    let start = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) - 60)
    try SleepRepository.startSleep(babyID: profile.id, kind: .nap, at: start, in: db)
    try await counter.wait(forAtLeast: 2)

    try SleepRepository.endActiveSleep(babyID: profile.id, at: start.addingTimeInterval(60), in: db)
    try await counter.wait(forAtLeast: 3)

    #expect(counter.value >= 3)
  }
}

private final class ChangeCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0

  var value: Int {
    lock.withLock { count }
  }

  func increment() {
    lock.withLock { count += 1 }
  }

  func wait(forAtLeast target: Int, timeoutSeconds: Double = 2.0) async throws {
    let deadline = Date().addingTimeInterval(timeoutSeconds)
    while value < target && Date() < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(value >= target)
  }
}
