import LunaCore
import LunaStorage
import OSLog
import SQLiteData
import SwiftUI
import WidgetKit
#if os(iOS)
import UIKit
#endif

enum LunaTab: String, Hashable, CaseIterable {
  case today
  case days
  case nights
  case settings
}

struct RootView: View {
  let syncController: LunaSyncController

  @Environment(\.scenePhase) private var scenePhase

  @FetchAll(BabyProfile.order { $0.updatedAt.asc() })
  private var babies: [BabyProfile]

  @FetchAll(SleepSession.order { $0.startDate.asc() })
  private var sessionRows: [SleepSession]

  @AppStorage("luna.appearance", store: LunaEnvironment.sharedDefaults)
  private var appearanceRaw: String = AppAppearance.system.rawValue

  #if os(iOS) && canImport(ActivityKit)
  @AppStorage(SleepLiveActivityAttributes.showAwakeLiveActivityDefaultsKey, store: LunaEnvironment.sharedDefaults)
  private var showAwakeLiveActivity: Bool = true
  #endif

  @SceneStorage("luna.selectedTab")
  private var selectedTabRaw: String = LunaTab.today.rawValue

  @State private var writeErrorMessage: String?

  private let logger = Logger(subsystem: "com.maxgariepy.luna", category: "Database")

  private var appearanceBinding: Binding<AppAppearance> {
    Binding(
      get: { AppAppearance(rawValue: appearanceRaw) ?? .system },
      set: { appearanceRaw = $0.rawValue }
    )
  }

  private var selectedTabBinding: Binding<LunaTab> {
    Binding(
      get: { LunaTab(rawValue: selectedTabRaw) ?? .today },
      set: { selectedTabRaw = $0.rawValue }
    )
  }

  private var primaryBaby: BabyProfile? {
    SleepRepository.selectPrimaryBaby(babies: babies, sessions: sessionRows)
  }

  var body: some View {
    Group {
      if let babyRow = primaryBaby {
        mainInterface(babyRow: babyRow)
      } else {
        OnboardingView { profile, csvURL in
          performWrite("create baby profile") {
            try SleepRepository.saveBabyProfile(profile, in: syncController.database)
            if let csvURL {
              _ = try importCSV(from: csvURL, babyID: profile.id)
            }
          }
        }
      }
    }
    .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .system).preferredColorScheme)
    .alert(
      "Could Not Save",
      isPresented: Binding(
        get: { writeErrorMessage != nil },
        set: { if !$0 { writeErrorMessage = nil } }
      )
    ) {
      Button("OK", role: .cancel) {
        writeErrorMessage = nil
      }
    } message: {
      Text(writeErrorMessage ?? "")
    }
    .onChange(of: sessionRows) { _, _ in
      reconcileSideEffects()
    }
    .onChange(of: babies) { _, _ in
      reconcileSideEffects()
    }
    .task {
      reconcileSideEffects()
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      if phase == .active {
        reconcileSideEffects()
      }
    }
    #if os(iOS)
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
      reconcileSideEffects()
    }
    #endif
    #if os(iOS) && canImport(ActivityKit)
    .onChange(of: showAwakeLiveActivity) { _, _ in
      reconcileSideEffects()
    }
    #endif
  }

  @ViewBuilder
  private func mainInterface(babyRow: BabyProfile) -> some View {
    let baby = babyRow.toCore()
    let sessions = sessionRows.filter { $0.babyID == baby.id }.map { $0.toCore() }
    let prediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: .now)

    let tabView = TabView(selection: selectedTabBinding) {
      Tab("Today", systemImage: "clock", value: LunaTab.today) {
        NavigationStack {
          TodayView(
            baby: baby,
            prediction: prediction,
            onStartSleep: { kind in
              performWrite("start sleep") {
                _ = try SleepRepository.startSleep(babyID: baby.id, kind: kind, in: syncController.database)
              }
            },
            onEndSleep: { sessionID in
              performWrite("end sleep") {
                _ = try SleepRepository.endActiveSleep(
                  babyID: baby.id,
                  sessionID: sessionID,
                  in: syncController.database
                )
              }
            },
            onSaveSession: { session in
              performWrite("save sleep entry") {
                try SleepRepository.saveSession(session, in: syncController.database)
              }
            },
            onDeleteSession: { id in
              performWrite("delete sleep entry") {
                try SleepRepository.deleteSession(id: id, in: syncController.database)
              }
            },
            onQuickNudge: { delta in
              var updated = baby
              updated.sweetSpotOffsetMinutes = delta == 0 ? 0 : max(-30, min(30, updated.sweetSpotOffsetMinutes + delta))
              performWrite("update DreamWindow offset") {
                try SleepRepository.saveBabyProfile(updated, in: syncController.database)
              }
            }
          )
        }
      }

      Tab("Days", systemImage: "calendar", value: LunaTab.days) {
        NavigationStack {
          DaysView(
            baby: baby,
            sessions: sessions,
            prediction: prediction,
            onSaveSession: { session in
              performWrite("save sleep entry") {
                try SleepRepository.saveSession(session, in: syncController.database)
              }
            },
            onDeleteSession: { id in
              performWrite("delete sleep entry") {
                try SleepRepository.deleteSession(id: id, in: syncController.database)
              }
            }
          )
        }
      }

      Tab("Nights", systemImage: "moon.fill", value: LunaTab.nights) {
        NavigationStack {
          NightInsightsView(sessions: sessions)
        }
      }

      Tab("Settings", systemImage: "gearshape", value: LunaTab.settings) {
        NavigationStack {
          SettingsView(
            baby: babyRow,
            sessions: sessions,
            isCloudSyncAvailable: syncController.isCloudSyncAvailable,
            appearance: appearanceBinding,
            onSaveBaby: { updated in
              performWrite("save baby profile") {
                try SleepRepository.saveBabyProfile(updated, in: syncController.database)
              }
            },
            onShareBaby: {
              try await syncController.share(baby: babyRow)
            },
            onSyncNow: {
              await syncController.syncNow()
            },
            onImportCSV: { url in
              let res = try importCSV(from: url, babyID: baby.id)
              notifyStateChanged()
              return res
            },
            onRestartLiveActivity: {
              #if os(iOS) && canImport(ActivityKit)
              let currentPrediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: .now)
              return await LiveActivityManager.forceRestart(baby: baby, prediction: currentPrediction)
              #else
              return "Unavailable"
              #endif
            }
          )
        }
      }
    }
    .tabViewStyle(.tabBarOnly)
    .tint(LunaColors.warm)

    #if os(iOS)
    if #available(iOS 26.1, *) {
      tabView
        .tabViewBottomAccessory(isEnabled: prediction?.isActiveSleep == true && selectedTabBinding.wrappedValue != .today) {
          if let prediction, let active = prediction.activeSession {
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
              HStack(spacing: 12) {
                Image(systemName: "moon.fill")
                  .foregroundStyle(LunaColors.warm)
                Text(prediction.label)
                  .font(.subheadline.weight(.semibold))
                Spacer()
                Text(SleepFormatting.elapsedClock(interval: active.duration(asOf: ctx.date)))
                  .font(.subheadline.weight(.semibold))
                  .monospacedDigit()
                Button("End") {
                  performWrite("end sleep") {
                    _ = try SleepRepository.endActiveSleep(
                      babyID: baby.id,
                      sessionID: active.id,
                      in: syncController.database
                    )
                  }
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(LunaColors.warm))
                .foregroundStyle(.white)
              }
              .padding(.horizontal, 14)
            }
          }
        }
    } else {
      tabView
    }
    #else
    tabView
    #endif
  }

  private func importCSV(from url: URL, babyID: UUID) throws -> HuckleberryImportResult {
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed {
        url.stopAccessingSecurityScopedResource()
      }
    }
    let data = try Data(contentsOf: url)
    return try SleepRepository.importHuckleberryCSV(data: data, babyID: babyID, in: syncController.database)
  }

  private func performWrite(_ operation: String, _ work: () throws -> Void) {
    do {
      try work()
      notifyStateChanged()
    } catch {
      logger.error("Failed to \(operation): \(error.localizedDescription)")
      writeErrorMessage = "Couldn't \(operation). \(error.localizedDescription)"
    }
  }

  private func notifyStateChanged() {
    WidgetCenter.shared.reloadAllTimelines()
    reconcileSideEffects()
  }

  private func reconcileSideEffects() {
    guard let babyRow = primaryBaby else { return }
    let baby = babyRow.toCore()
    let sessions = sessionRows.filter { $0.babyID == baby.id }.map { $0.toCore() }
    let prediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: .now)
    WidgetCenter.shared.reloadAllTimelines()
    Task {
      await SleepWindowNotificationScheduler.reschedule(profile: baby, prediction: prediction)
      #if os(iOS) && canImport(ActivityKit)
      await LiveActivityManager.reconcile(baby: baby, prediction: prediction)
      #endif
    }
  }
}
