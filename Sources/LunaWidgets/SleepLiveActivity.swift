#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import AppIntents
import LunaCore
import LunaStorage
import SwiftUI
import WidgetKit

struct SleepLiveActivity: Widget {
  private let warm = Color(red: 222 / 255, green: 138 / 255, blue: 94 / 255)

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: SleepLiveActivityAttributes.self) { context in
      HStack(spacing: 14) {
        VStack(alignment: .leading, spacing: 3) {
          Text("Sleeping · \(context.state.label)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(warm)
          Text(context.state.startDate, style: .timer)
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(.white)
            .monospacedDigit()
          Text("Started \(SleepFormatting.shortTime(context.state.startDate))")
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.72))
        }

        Spacer()

        Button(intent: EndSleepIntent()) {
          Text("Wake")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(.white.opacity(0.18)))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
      }
      .padding(16)
      .activityBackgroundTint(Color(red: 18 / 255, green: 18 / 255, blue: 20 / 255))
      .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Label(context.state.label, systemImage: "moon.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(warm)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text(context.state.startDate, style: .timer)
            .font(.headline)
            .monospacedDigit()
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack {
            if let wakeBy = context.state.recommendedWakeBy {
              Text("Wake by \(SleepFormatting.compactTime(wakeBy))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            } else {
              Text("Started \(SleepFormatting.compactTime(context.state.startDate))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(intent: EndSleepIntent()) {
              Text("Wake")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(warm))
                .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
          }
          .padding(.top, 4)
        }
      } compactLeading: {
        Image(systemName: "moon.fill")
          .foregroundStyle(warm)
      } compactTrailing: {
        Text(context.state.startDate, style: .timer)
          .font(.caption2.weight(.semibold))
          .monospacedDigit()
          .frame(maxWidth: 46)
      } minimal: {
        Image(systemName: "moon.fill")
          .foregroundStyle(warm)
      }
    }
  }
}
#endif
