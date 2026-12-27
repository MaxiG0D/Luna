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
import Combine
import GRDB
#endif

@main
struct LunaApp: App {
  #if os(iOS)
  @UIApplicationDelegateAdaptor(LunaAppDelegate.self) private var appDelegate
  #elseif os(macOS)
  @NSApplicationDelegateAdaptor(LunaMacAppDelegate.self) private var appDelegate
  @StateObject private var updater = LunaMacUpdater()
  @StateObject private var menuBar = MacMenuBarMonitor(database: Self.syncController.database)
  #endif

  static let syncController: LunaSyncController = {
    let isExporting = CommandLine.arguments.contains("--export-readme-images")
    return try! LunaRuntime.sharedSyncController(inMemory: isExporting, enableCloudSync: !isExporting)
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
      MacMenuBarView(syncController: Self.syncController, updater: updater, menuBar: menuBar)
    } label: {
      if let elapsed = menuBar.elapsedText {
        Label(elapsed, systemImage: menuBar.iconName)
      } else {
        Image(systemName: menuBar.iconName)
      }
    }
    #endif
  }
}

#if os(macOS)
@MainActor
private final class MacMenuBarMonitor: ObservableObject {
  @Published private(set) var iconName: String = "moon.fill"
  @Published private(set) var elapsedText: String?

  private let database: any DatabaseWriter
  nonisolated(unsafe) private var pollTask: Task<Void, Never>?

  init(database: any DatabaseWriter) {
    self.database = database
    refresh()
    pollTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(15))
        guard !Task.isCancelled else { break }
        self?.refresh()
      }
    }
  }

  deinit {
    pollTask?.cancel()
  }

  func refresh() {
    let snapshot = try? SleepRepository.fetchSnapshot(from: database)
    let newIcon: String
    let newText: String?
    if let prediction = snapshot?.prediction, prediction.isActiveSleep, let active = prediction.activeSession {
      newIcon = "moon.zzz.fill"
      newText = SleepFormatting.duration(interval: active.duration(asOf: .now))
    } else {
      newIcon = "moon.fill"
      newText = nil
    }
    if iconName != newIcon {
      iconName = newIcon
    }
    if elapsedText != newText {
      elapsedText = newText
    }
  }
}

private struct MacMenuBarView: View {
  let syncController: LunaSyncController
  @ObservedObject var updater: LunaMacUpdater
  @ObservedObject var menuBar: MacMenuBarMonitor

  var body: some View {
    let snapshot = try? SleepRepository.fetchSnapshot(from: syncController.database)
    VStack(alignment: .leading, spacing: 8) {
      if let baby = snapshot?.baby, let prediction = snapshot?.prediction {
        if prediction.isActiveSleep, let active = prediction.activeSession {
          Text("Sleeping · \(prediction.label)")
            .font(.headline)
          TimelineView(.periodic(from: active.startDate.addingTimeInterval(0.05), by: 1)) { ctx in
            Text("\(SleepFormatting.elapsedClock(interval: active.duration(asOf: ctx.date))) · Started \(SleepFormatting.compactTime(active.startDate))")
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
          Button("End \(prediction.label)") {
            _ = try? SleepRepository.endActiveSleep(babyID: baby.id, sessionID: active.id, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
            menuBar.refresh()
          }
        } else if prediction.isNightWake, let wakeDate = prediction.lastWakeDate {
          Text("Night wake")
            .font(.headline)
          TimelineView(.periodic(from: wakeDate.addingTimeInterval(0.05), by: 1)) { ctx in
            Text("\(SleepFormatting.elapsedClock(interval: max(0, ctx.date.timeIntervalSince(wakeDate)))) · Awake since \(SleepFormatting.compactTime(wakeDate))")
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
          Button("Resume Night") {
            _ = try? SleepRepository.startSleep(babyID: baby.id, kind: .night, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
            menuBar.refresh()
          }
        } else {
          Text("\(prediction.label) · \(SleepFormatting.shortTime(prediction.windowCenter))")
            .font(.headline)
            .monospacedDigit()
          Button("Start \(prediction.label)") {
            _ = try? SleepRepository.startSleep(babyID: baby.id, kind: prediction.kind, in: syncController.database)
            WidgetCenter.shared.reloadAllTimelines()
            menuBar.refresh()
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

final class LunaMacAppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    let args = CommandLine.arguments
    if let idx = args.firstIndex(of: "--export-readme-images"), idx + 1 < args.count {
      let outDir = URL(fileURLWithPath: args[idx + 1])
      Task { @MainActor in
        await DemoShowcase.exportAll(to: outDir)
        NSApp.terminate(nil)
      }
      return
    }
    NSApp.registerForRemoteNotifications()
    Task {
      await LunaSideEffectsCoordinator.shared.startObserving(database: LunaApp.syncController.database)
    }
  }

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
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    application.registerForRemoteNotifications()
    Task {
      await LunaSideEffectsCoordinator.shared.startObserving(database: LunaApp.syncController.database)
    }
    return true
  }

  func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any]
  ) async -> UIBackgroundFetchResult {
    guard CKNotification(fromRemoteNotificationDictionary: userInfo) != nil else {
      return .noData
    }
    await LunaSideEffectsCoordinator.shared.startObserving(database: LunaApp.syncController.database)
    if let engine = LunaApp.syncController.syncEngine {
      try? await engine.fetchChanges()
    }
    await LunaSideEffectsCoordinator.shared.reconcileNow(database: LunaApp.syncController.database)
    return .newData
  }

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
