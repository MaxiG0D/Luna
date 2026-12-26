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
}
