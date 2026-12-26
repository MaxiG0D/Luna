import CloudKit
import Dependencies
import LunaCore
import LunaStorage
import SQLiteData
import SwiftUI
import WidgetKit

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

@main
struct LunaApp: App {
  #if os(iOS)
  @UIApplicationDelegateAdaptor(LunaAppDelegate.self) private var appDelegate
  #elseif os(macOS)
  @NSApplicationDelegateAdaptor(LunaMacAppDelegate.self) private var appDelegate
  @StateObject private var updater = LunaMacUpdater()
  #endif

  static let syncController: LunaSyncController = {
    let db = try! LunaDatabase.makeDatabase(inMemory: false, attachMetadata: true)
    return LunaSyncController(database: db, enableCloudSync: true)
  }()

  init() {
    let controller = Self.syncController
    prepareDependencies {
      $0.defaultDatabase = controller.database
      if let engine = controller.syncEngine {
        $0.defaultSyncEngine = engine
      }
    }
  }

  var body: some Scene {
    WindowGroup {
      RootView(syncController: Self.syncController)
    }
    #if os(macOS)
    .defaultSize(width: 980, height: 680)
    .commands {
      LunaUpdateCommands(updater: updater)
    }
    #endif

    #if os(macOS)
    MenuBarExtra {
      MacMenuBarView(syncController: Self.syncController, updater: updater)
    } label: {
      MacMenuBarLabel()
    }
    #endif
  }
}

#if os(macOS)
private struct MacMenuBarLabel: View {
  @FetchAll(BabyProfile.order { $0.updatedAt.asc() })
  private var babies: [BabyProfile]

  @FetchAll(SleepSession.order { $0.startDate.asc() })
  private var sessionRows: [SleepSession]

  var body: some View {
    let baby = primaryBaby(babies: babies, sessions: sessionRows)?.toCore()
    let active = baby.flatMap { profile in
      sessionRows.last(where: { $0.babyID == profile.id && $0.endDate == nil })?.toCore()
    }

    if let active {
      TimelineView(.periodic(from: .now, by: 15)) { context in
        HStack(spacing: 4) {
          Image(systemName: "moon.zzz.fill")
          Text(SleepFormatting.duration(interval: active.duration(asOf: context.date)))
            .monospacedDigit()
        }
      }
    } else {
      Image(systemName: "moon.fill")
    }
  }
}

private struct MacMenuBarView: View {
  let syncController: LunaSyncController
  @ObservedObject var updater: LunaMacUpdater

  @FetchAll(BabyProfile.order { $0.updatedAt.asc() })
  private var babies: [BabyProfile]

  @FetchAll(SleepSession.order { $0.startDate.asc() })
  private var sessionRows: [SleepSession]

  var body: some View {
    let baby = primaryBaby(babies: babies, sessions: sessionRows)?.toCore()
    let sessions = baby.map { profile in
      sessionRows.filter { $0.babyID == profile.id }.map { $0.toCore() }
    } ?? []
    let prediction = baby.flatMap { SweetSpotEngine.predict(for: $0, sessions: sessions, now: .now) }

    VStack(alignment: .leading, spacing: 8) {
      if let baby, let prediction {
        if prediction.isActiveSleep, let active = prediction.activeSession {
          TimelineView(.periodic(from: .now, by: 15)) { context in
            VStack(alignment: .leading, spacing: 2) {
              Text("Sleeping · \(prediction.label)")
                .font(.headline)
              Text("\(SleepFormatting.elapsedClock(interval: active.duration(asOf: context.date))) · Started \(SleepFormatting.compactTime(active.startDate))")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
          }
          Button("End \(prediction.label)") {
            _ = try? SleepRepository.endActiveSleep(babyID: baby.id, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
          }
        } else {
          Text("\(prediction.label) · \(SleepFormatting.shortTime(prediction.windowCenter))")
            .font(.headline)
            .monospacedDigit()
          Button("Start \(prediction.label)") {
            _ = try? SleepRepository.startSleep(babyID: baby.id, kind: prediction.kind, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
          }
        }
      } else {
        Text("Luna")
          .font(.headline)
      }
      Divider()
      Button("Check for Updates…", action: updater.check)
        .disabled(!updater.canCheck)
      Button("Quit Luna") {
        NSApplication.shared.terminate(nil)
      }
    }
    .padding(8)
  }
}

private func primaryBaby(babies: [BabyProfile], sessions: [SleepSession]) -> BabyProfile? {
  guard !babies.isEmpty else { return nil }
  let countsByBaby = Dictionary(grouping: sessions, by: \.babyID).mapValues(\.count)
  return babies.max { lhs, rhs in
    let lhsCount = countsByBaby[lhs.id, default: 0]
    let rhsCount = countsByBaby[rhs.id, default: 0]
    if lhsCount != rhsCount {
      return lhsCount < rhsCount
    }
    return lhs.updatedAt > rhs.updatedAt
  }
}

final class LunaMacAppDelegate: NSObject, NSApplicationDelegate {
  func application(
    _ application: NSApplication,
    userDidAcceptCloudKitShareWith metadata: CKShare.Metadata
  ) {
    Task {
      try? await LunaApp.syncController.acceptShare(metadata: metadata)
    }
  }
}
#endif

#if os(iOS)
final class LunaAppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    configurationForConnecting connectingSceneSession: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    configuration.delegateClass = LunaSceneDelegate.self
    return configuration
  }
}

final class LunaSceneDelegate: NSObject, UIWindowSceneDelegate {
  func windowScene(
    _ windowScene: UIWindowScene,
    userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
  ) {
    Task {
      try? await LunaApp.syncController.acceptShare(metadata: cloudKitShareMetadata)
    }
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let metadata = connectionOptions.cloudKitShareMetadata else { return }
    Task {
      try? await LunaApp.syncController.acceptShare(metadata: metadata)
    }
  }
}
#endif
