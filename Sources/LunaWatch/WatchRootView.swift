import LunaCore
import LunaStorage
import SQLiteData
import SwiftUI
import WidgetKit

struct WatchRootView: View {
  let syncController: LunaSyncController

  @FetchAll(BabyProfile.order { $0.updatedAt.asc() })
  private var babies: [BabyProfile]

  @FetchAll(SleepSession.order { $0.startDate.asc() })
  private var sessionRows: [SleepSession]

  private let warm = Color(red: 222 / 255, green: 138 / 255, blue: 94 / 255)
  private let darkInk = Color(red: 20 / 255, green: 12 / 255, blue: 8 / 255)

  var body: some View {
    Group {
      if let babyRow = SleepRepository.selectPrimaryBaby(babies: babies, sessions: sessionRows) {
        let baby = babyRow.toCore()
        let sessions = sessionRows.filter { $0.babyID == baby.id }.map { $0.toCore() }
        let prediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: .now)
        let report = NightWakeAnalyzer.analyze(sessions: sessions, rangeDays: 2, endingAt: .now)

        ScrollView {
          VStack(spacing: 10) {
            if let prediction {
              if prediction.isActiveSleep, let active = prediction.activeSession {
                VStack(spacing: 2) {
                  Text("Sleeping · \(prediction.label)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(warm)
                  Text(active.startDate, style: .timer)
                    .font(.system(.title2, design: .default).bold())
                    .monospacedDigit()
                }
                .padding(.top, 4)

                Button {
                  _ = try? SleepRepository.endActiveSleep(babyID: baby.id, sessionID: active.id, in: syncController.database)
                  WidgetCenter.shared.reloadAllTimelines()
                } label: {
                  Text("End Sleep")
                    .font(.headline)
                    .foregroundStyle(darkInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(warm))
                }
                .buttonStyle(.plain)
              } else if prediction.isNightWake, let wakeDate = prediction.lastWakeDate {
                VStack(spacing: 2) {
                  Text("Night wake")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                  Text(wakeDate, style: .timer)
                    .font(.system(.title2, design: .default).bold())
                    .monospacedDigit()
                  Text("Awake since \(SleepFormatting.compactTime(wakeDate))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                .padding(.top, 4)

                Button {
                  _ = try? SleepRepository.startSleep(babyID: baby.id, kind: .night, in: syncController.database)
                  WidgetCenter.shared.reloadAllTimelines()
                } label: {
                  Text("Resume Night")
                    .font(.headline)
                    .foregroundStyle(darkInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(warm))
                }
                .buttonStyle(.plain)
              } else {
                VStack(spacing: 2) {
                  Text("Next · \(prediction.label)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                  Text(SleepFormatting.shortTime(prediction.windowCenter))
                    .font(.system(.title2, design: .default).bold())
                    .monospacedDigit()
                  let mins = prediction.minutesUntilCenter(asOf: .now)
                  Text(mins > 0 ? "in \(SleepFormatting.duration(minutes: mins))" : "DreamWindow now")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(warm)
                    .monospacedDigit()
                }
                .padding(.top, 4)

                Button {
                  _ = try? SleepRepository.startSleep(babyID: baby.id, kind: prediction.kind, in: syncController.database)
                  WidgetCenter.shared.reloadAllTimelines()
                } label: {
                  Text("Start Sleep")
                    .font(.headline)
                    .foregroundStyle(darkInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(warm))
                }
                .buttonStyle(.plain)
              }

              VStack(spacing: 4) {
                HStack {
                  Text("Day sleep")
                    .foregroundStyle(.secondary)
                  Spacer()
                  Text(SleepFormatting.duration(minutes: prediction.todayDaySleepMinutes))
                    .monospacedDigit()
                }
                if let latest = report.nights.last {
                  HStack {
                    Text("Last night")
                      .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(latest.wakeCount) wakes")
                      .monospacedDigit()
                  }
                }
              }
              .font(.caption2)
              .padding(.top, 6)
            } else {
              Button {
                _ = try? SleepRepository.startSleep(babyID: baby.id, kind: .nap, in: syncController.database)
                WidgetCenter.shared.reloadAllTimelines()
              } label: {
                Text("Start Sleep")
                  .font(.headline)
                  .foregroundStyle(darkInk)
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 10)
                  .background(Capsule().fill(warm))
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, 6)
        }
      } else {
        VStack(spacing: 6) {
          Image(systemName: "moon.fill")
            .foregroundStyle(warm)
          Text("Open Luna on iPhone to set up.")
            .font(.caption)
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
        }
      }
    }
    .onChange(of: sessionRows) { _, _ in
      WidgetCenter.shared.reloadAllTimelines()
    }
  }
}
