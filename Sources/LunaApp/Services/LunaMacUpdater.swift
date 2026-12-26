#if os(macOS)
import AppKit
import Combine
import Sparkle
import SwiftUI

/// Automatic updates on macOS via Sparkle 2.
/// Reads `SUFeedURL` and `SUPublicEDKey` from `Info.plist`.
@MainActor
final class LunaMacUpdater: ObservableObject {
  @Published private(set) var canCheck = false
  private let controller: SPUStandardUpdaterController

  init() {
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    let feedURL = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
    let configured = !key.isEmpty && !feedURL.isEmpty
    controller = SPUStandardUpdaterController(
      startingUpdater: configured,
      updaterDelegate: nil,
      userDriverDelegate: nil
    )
    controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
  }

  func check() {
    NSApp.activate(ignoringOtherApps: true)
    controller.checkForUpdates(nil)
  }
}

struct LunaUpdateCommands: Commands {
  @ObservedObject var updater: LunaMacUpdater

  var body: some Commands {
    CommandGroup(after: .appInfo) {
      Button("Check for Updates…", action: updater.check)
        .disabled(!updater.canCheck)
    }
  }
}
#endif
