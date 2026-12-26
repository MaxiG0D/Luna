import Dependencies
import LunaCore
import LunaStorage
import SQLiteData
import SwiftUI
import WidgetKit

@main
struct LunaWatchApp: App {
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
      WatchRootView(syncController: Self.syncController)
    }
  }
}
