import CloudKit
import SQLiteData
import SwiftUI

#if os(iOS) && canImport(UIKit)
struct LunaCloudShareSheet: View {
  let sharedRecord: SharedRecord
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    CloudSharingView(
      sharedRecord: sharedRecord,
      didFinish: { _ in dismiss() },
      didStopSharing: { dismiss() }
    )
  }
}
#elseif os(macOS)
import AppKit
import LunaStorage

struct LunaCloudShareSheet: View {
  let sharedRecord: SharedRecord
  @Environment(\.dismiss) private var dismiss
  @State private var didLaunchSystemSheet = false
  @State private var fallbackVisible = false

  var body: some View {
    VStack(spacing: 18) {
      Image(systemName: "person.2.circle.fill")
        .font(.system(size: 40))
        .foregroundStyle(LunaColors.warm)

      VStack(spacing: 6) {
        Text("Share via iCloud")
          .font(.title3.weight(.semibold))
        Text("Invite your partner to view and log sleep together in real time.")
          .font(.callout)
          .foregroundStyle(LunaColors.inkSecondary)
          .multilineTextAlignment(.center)
      }

      if let service = NSSharingService(named: .cloudSharing), !fallbackVisible {
        Button {
          presentNativeShare(using: service)
        } label: {
          Label("Open iCloud Sharing", systemImage: "person.badge.plus")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(LunaColors.warm)
      } else if let url = sharedRecord.share.url {
        ShareLink(item: url) {
          Label("Send Invite Link", systemImage: "square.and.arrow.up")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(LunaColors.warm)

        Button("Copy Link") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(url.absoluteString, forType: .string)
        }
        .buttonStyle(.bordered)
      } else {
        Text("Preparing share link…")
          .font(.footnote)
          .foregroundStyle(LunaColors.inkSecondary)
      }

      Button("Done") { dismiss() }
        .keyboardShortcut(.defaultAction)
    }
    .padding(24)
    .frame(width: 340)
    .onAppear {
      if !didLaunchSystemSheet, let service = NSSharingService(named: .cloudSharing) {
        didLaunchSystemSheet = true
        presentNativeShare(using: service)
      } else if NSSharingService(named: .cloudSharing) == nil {
        fallbackVisible = true
      }
    }
  }

  private func presentNativeShare(using service: NSSharingService) {
    let provider = NSItemProvider()
    let container = CKContainer(identifier: LunaEnvironment.cloudKitContainerID)
    provider.registerCKShare(
      sharedRecord.share,
      container: container,
      allowedSharingOptions: .standard
    )
    if service.canPerform(withItems: [provider]) {
      service.perform(withItems: [provider])
    } else {
      fallbackVisible = true
    }
  }
}
#endif
