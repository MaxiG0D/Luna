#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import AppIntents
import LunaCore
import LunaStorage
import SwiftUI
import WidgetKit

struct SleepLiveActivity: Widget {
  private let twilightNavy = Color(red: 17 / 255, green: 21 / 255, blue: 31 / 255)
  private let moonGold = Color(red: 240 / 255, green: 166 / 255, blue: 113 / 255)
  private let deepApricot = Color(red: 212 / 255, green: 126 / 255, blue: 77 / 255)
  private let ivory = Color(red: 244 / 255, green: 241 / 255, blue: 236 / 255)
  private let darkEspresso = Color(red: 24 / 255, green: 15 / 255, blue: 10 / 255)

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: SleepLiveActivityAttributes.self) { context in
      SleepLockScreenView(context: context)
        .activityBackgroundTint(twilightNavy)
        .activitySystemActionForegroundColor(ivory)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 6) {
            Image("LunaMoonBadge")
              .resizable()
              .scaledToFill()
              .frame(width: 24, height: 24)
              .clipShape(Circle())
              .overlay(Circle().stroke(moonGold.opacity(0.45), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
              Text(context.attributes.babyName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(ivory)
                .lineLimit(1)
              Text(context.state.label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(moonGold)
                .lineLimit(1)
            }
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text(context.state.startDate, style: .timer)
            .font(.title3.bold())
            .foregroundStyle(ivory)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack {
            Text(subtitleText(for: context.state))
              .font(.caption2)
              .foregroundStyle(.secondary)
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.85)
            Spacer()
            Button(intent: EndSleepIntent(sessionID: context.attributes.sessionID.uuidString)) {
              Label("Wake", systemImage: "stop.fill")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                  Capsule().fill(
                    LinearGradient(
                      colors: [moonGold, deepApricot],
                      startPoint: .topLeading,
                      endPoint: .bottomTrailing
                    )
                  )
                )
                .foregroundStyle(darkEspresso)
            }
            .buttonStyle(.plain)
          }
          .padding(.top, 4)
        }
      } compactLeading: {
        Image(systemName: "moon.zzz.fill")
          .foregroundStyle(moonGold)
      } compactTrailing: {
        Text(context.state.startDate, style: .timer)
          .font(.caption2.weight(.semibold))
          .monospacedDigit()
          .multilineTextAlignment(.trailing)
          .frame(maxWidth: 48)
      } minimal: {
        Image(systemName: "moon.zzz.fill")
          .foregroundStyle(moonGold)
      }
    }
    .supplementalActivityFamilies([.small])
  }

  private func subtitleText(for state: SleepLiveActivityAttributes.ContentState) -> String {
    if let wakeBy = state.recommendedWakeBy {
      return "Since \(SleepFormatting.compactTime(state.startDate)) · Cap \(SleepFormatting.compactTime(wakeBy))"
    }
    return "Since \(SleepFormatting.compactTime(state.startDate))"
  }
}

private struct SleepLockScreenView: View {
  @Environment(\.activityFamily) private var activityFamily
  let context: ActivityViewContext<SleepLiveActivityAttributes>

  private let twilightNavy = Color(red: 17 / 255, green: 21 / 255, blue: 31 / 255)
  private let moonGold = Color(red: 240 / 255, green: 166 / 255, blue: 113 / 255)
  private let deepApricot = Color(red: 212 / 255, green: 126 / 255, blue: 77 / 255)
  private let napGlow = Color(red: 110 / 255, green: 168 / 255, blue: 189 / 255)
  private let nightGlow = Color(red: 99 / 255, green: 130 / 255, blue: 184 / 255)
  private let ivory = Color(red: 244 / 255, green: 241 / 255, blue: 236 / 255)
  private let darkEspresso = Color(red: 24 / 255, green: 15 / 255, blue: 10 / 255)

  var body: some View {
    if activityFamily == .small {
      compactBanner
    } else {
      fullBanner
    }
  }

  private var compactBanner: some View {
    HStack(spacing: 8) {
      Image("LunaMoonBadge")
        .resizable()
        .scaledToFill()
        .frame(width: 28, height: 28)
        .clipShape(Circle())
        .overlay(Circle().stroke(moonGold.opacity(0.45), lineWidth: 1))

      VStack(alignment: .leading, spacing: 1) {
        Text(context.state.label)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(moonGold)
          .lineLimit(1)
        Text(context.attributes.babyName)
          .font(.caption2)
          .foregroundStyle(ivory.opacity(0.8))
          .lineLimit(1)
      }

      Spacer(minLength: 4)

      Text(context.state.startDate, style: .timer)
        .font(.headline.bold())
        .foregroundStyle(ivory)
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
  }

  private var fullBanner: some View {
    let trailingGlow = context.state.isNight ? nightGlow : napGlow

    return ZStack {
      LinearGradient(
        colors: [twilightNavy, Color(red: 13 / 255, green: 16 / 255, blue: 24 / 255)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      RadialGradient(
        colors: [moonGold.opacity(0.14), .clear],
        center: UnitPoint(x: 0.14, y: 0.42),
        startRadius: 4,
        endRadius: 96
      )

      RadialGradient(
        colors: [trailingGlow.opacity(0.12), .clear],
        center: UnitPoint(x: 0.88, y: 0.55),
        startRadius: 4,
        endRadius: 110
      )

      HStack(alignment: .center, spacing: 12) {
        VStack(spacing: 5) {
          Image("LunaMoonBadge")
            .resizable()
            .scaledToFill()
            .frame(width: 48, height: 48)
            .clipShape(Circle())
            .overlay(Circle().stroke(moonGold.opacity(0.45), lineWidth: 1.5))

          Text(context.attributes.babyName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(ivory.opacity(0.88))
            .lineLimit(1)
        }
        .frame(width: 58)

        VStack(spacing: 3) {
          HStack(spacing: 4) {
            Image(systemName: context.state.isNight ? "moon.stars.fill" : "moon.fill")
              .font(.caption2.weight(.semibold))
            Text(context.state.label)
              .font(.caption.weight(.semibold))
          }
          .foregroundStyle(moonGold)

          Text(context.state.startDate, style: .timer)
            .font(.system(size: 38, weight: .bold))
            .tracking(-1)
            .foregroundStyle(ivory)
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

          if let wakeBy = context.state.recommendedWakeBy {
            Text("Since \(SleepFormatting.compactTime(context.state.startDate)) · Cap \(SleepFormatting.compactTime(wakeBy))")
              .font(.caption2.weight(.medium))
              .foregroundStyle(ivory.opacity(0.72))
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.85)
          } else {
            HStack(spacing: 4) {
              Image(systemName: "moon.zzz.fill")
                .font(.caption2)
              Text("Sleeping since \(SleepFormatting.compactTime(context.state.startDate))")
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(ivory.opacity(0.72))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.85)
          }
        }
        .frame(maxWidth: .infinity)

        VStack(spacing: 5) {
          Button(intent: EndSleepIntent(sessionID: context.attributes.sessionID.uuidString)) {
            ZStack {
              Circle()
                .fill(
                  LinearGradient(
                    colors: [moonGold, deepApricot],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                  )
                )
                .frame(width: 48, height: 48)
              RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(darkEspresso)
                .frame(width: 16, height: 16)
            }
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Wake \(context.attributes.babyName)")

          Text("Wake")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(ivory.opacity(0.82))
            .lineLimit(1)
        }
        .frame(width: 58)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 14)
    }
  }
}
#endif
