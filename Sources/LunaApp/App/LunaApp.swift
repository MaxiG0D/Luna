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
    #endif

    #if os(macOS)
    MenuBarExtra {
      MacMenuBarView(syncController: Self.syncController)
    } label: {
      Image(systemName: "moon.fill")
    }
    #endif
  }
}

#if os(macOS)
private struct MacMenuBarView: View {
  let syncController: LunaSyncController

  var body: some View {
    let snapshot = try? SleepRepository.fetchSnapshot(from: syncController.database)
    VStack(alignment: .leading, spacing: 8) {
      if let baby = snapshot?.baby, let prediction = snapshot?.prediction {
        if prediction.isActiveSleep, let active = prediction.activeSession {
          Text("Sleeping · \(prediction.label)")
            .font(.headline)
          Text("Started \(SleepFormatting.shortTime(active.startDate))")
            .foregroundStyle(.secondary)
          Button("End \(prediction.label)") {
            _ = try? SleepRepository.endActiveSleep(babyID: baby.id, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
          }
        } else {
          Text("\(prediction.label) · \(SleepFormatting.shortTime(prediction.windowCenter))")
            .font(.headline)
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
      Button("Quit Luna") {
        NSApplication.shared.terminate(nil)
      }
    }
    .padding(8)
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
