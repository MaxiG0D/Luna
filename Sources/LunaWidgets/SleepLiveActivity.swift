#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import AppIntents
import LunaCore
import LunaStorage
import SwiftUI
import WidgetKit

private enum LiveActivityPalette {
  static let twilightNavy = Color(red: 17 / 255, green: 21 / 255, blue: 31 / 255)
  static let moonGold = Color(red: 240 / 255, green: 166 / 255, blue: 113 / 255)
  static let deepApricot = Color(red: 212 / 255, green: 126 / 255, blue: 77 / 255)
  static let napGlow = Color(red: 110 / 255, green: 168 / 255, blue: 189 / 255)
  static let nightGlow = Color(red: 99 / 255, green: 130 / 255, blue: 184 / 255)
  static let periwinkle = Color(red: 147 / 255, green: 174 / 255, blue: 230 / 255)
  static let ivory = Color(red: 244 / 255, green: 241 / 255, blue: 236 / 255)
  static let darkEspresso = Color(red: 24 / 255, green: 15 / 255, blue: 10 / 255)
}

struct SleepLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: SleepLiveActivityAttributes.self) { context in
      SleepLockScreenView(context: context)
        .activityBackgroundTint(LiveActivityPalette.twilightNavy)
        .activitySystemActionForegroundColor(LiveActivityPalette.ivory)
    } dynamicIsland: { context in
      let state = context.state
      let isReached = state.isTargetReached || context.isStale
      let accent = state.isNight && !state.isSleeping
        ? LiveActivityPalette.periwinkle
        : LiveActivityPalette.moonGold

      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 6) {
            Image("LunaMoonBadge")
              .resizable()
              .scaledToFill()
              .frame(width: 24, height: 24)
              .clipShape(Circle())
              .overlay(Circle().stroke(LiveActivityPalette.moonGold.opacity(0.45), lineWidth: 1))
            VStack(alignment: .leading, spacing: 1) {
              Text(context.attributes.babyName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(LiveActivityPalette.ivory)
                .lineLimit(1)
              Text(state.isSleeping || state.isNightWake ? state.label : "\(state.label) next")
                .font(.caption2.weight(.medium))
                .foregroundStyle(accent)
                .lineLimit(1)
            }
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          if state.isSleeping || state.isNightWake {
            Text(state.startDate, style: .timer)
              .font(.title3.bold())
              .foregroundStyle(LiveActivityPalette.ivory)
              .monospacedDigit()
              .multilineTextAlignment(.trailing)
          } else if let target = state.targetDate {
            VStack(alignment: .trailing, spacing: 1) {
              Text(SleepFormatting.shortTime(target))
                .font(.title3.bold())
                .foregroundStyle(LiveActivityPalette.ivory)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
              if !isReached && state.startDate < target {
                Text("in \(Text(target, style: .timer))")
                  .font(.caption2.weight(.medium))
                  .foregroundStyle(LiveActivityPalette.moonGold)
                  .monospacedDigit()
                  .multilineTextAlignment(.trailing)
                  .lineLimit(1)
                  .minimumScaleFactor(0.8)
              } else {
                Text("Now")
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(LiveActivityPalette.moonGold)
              }
            }
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack {
            Text(state.isSleeping ? sleepingSubtitleText(for: state) : (state.isNightWake ? "Awake since \(SleepFormatting.compactTime(state.startDate))" : awakeSubtitleText(for: state)))
              .font(.caption2)
              .foregroundStyle(state.isSleeping && isReached ? LiveActivityPalette.moonGold : .secondary)
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.8)
            Spacer()
            if state.isSleeping {
              Button(intent: EndSleepIntent(sessionID: state.sessionID?.uuidString)) {
                Label("Wake", systemImage: "stop.fill")
                  .font(.caption.weight(.semibold))
                  .padding(.horizontal, 12)
                  .padding(.vertical, 5)
                  .background(
                    Capsule().fill(
                      LinearGradient(
                        colors: [LiveActivityPalette.moonGold, LiveActivityPalette.deepApricot],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                      )
                    )
                  )
                  .foregroundStyle(LiveActivityPalette.darkEspresso)
              }
              .buttonStyle(.plain)
            } else {
              Button(intent: StartSleepIntent(isNight: state.isNight)) {
                Label(state.isNightWake ? "Resume" : "Start", systemImage: state.isNightWake ? "moon.stars.fill" : "moon.fill")
                  .font(.caption.weight(.semibold))
                  .padding(.horizontal, 12)
                  .padding(.vertical, 5)
                  .background(
                    Capsule().fill(
                      LinearGradient(
                        colors: [LiveActivityPalette.moonGold, LiveActivityPalette.deepApricot],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                      )
                    )
                  )
                  .foregroundStyle(LiveActivityPalette.darkEspresso)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.top, 4)
        }
      } compactLeading: {
        if state.isSleeping {
          Image(systemName: "moon.zzz.fill")
            .foregroundStyle(LiveActivityPalette.moonGold)
        } else if state.isNightWake {
          Image(systemName: "moon.stars.fill")
            .foregroundStyle(LiveActivityPalette.periwinkle)
        } else {
          Image(systemName: state.isNight ? "bed.double.fill" : "moon.fill")
            .foregroundStyle(accent)
        }
      } compactTrailing: {
        if state.isSleeping || state.isNightWake {
          Text(state.startDate, style: .timer)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 52)
        } else if let target = state.targetDate {
          Text(SleepFormatting.compactTime(target))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isReached ? LiveActivityPalette.moonGold : LiveActivityPalette.ivory)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.trailing)
        }
      } minimal: {
        if state.isSleeping {
          Image(systemName: "moon.zzz.fill")
            .foregroundStyle(LiveActivityPalette.moonGold)
        } else if state.isNightWake {
          Image(systemName: "moon.stars.fill")
            .foregroundStyle(LiveActivityPalette.periwinkle)
        } else {
          Image(systemName: state.isNight ? "bed.double.fill" : "moon.fill")
            .foregroundStyle(accent)
        }
      }
    }
    .supplementalActivityFamilies([.small])
  }

  private func sleepingSubtitleText(for state: SleepLiveActivityAttributes.ContentState) -> String {
    if let wakeBy = state.recommendedWakeBy, let bed = state.estimatedBedtime, !state.isNight {
      return "Cap \(SleepFormatting.compactTime(wakeBy)) · Bed ~\(SleepFormatting.compactTime(bed))"
    }
    if let wakeBy = state.recommendedWakeBy {
      return "Since \(SleepFormatting.compactTime(state.startDate)) · Cap \(SleepFormatting.compactTime(wakeBy))"
    }
    if let bed = state.estimatedBedtime, !state.isNight {
      return "Since \(SleepFormatting.compactTime(state.startDate)) · Bed ~\(SleepFormatting.compactTime(bed))"
    }
    return "Since \(SleepFormatting.compactTime(state.startDate))"
  }

  private func awakeSubtitleText(for state: SleepLiveActivityAttributes.ContentState) -> String {
    if !state.isNight, let bed = state.estimatedBedtime {
      if let start = state.windowStart, let end = state.windowEnd {
        return "\(SleepFormatting.compactTime(start))–\(SleepFormatting.compactTime(end)) · Bed ~\(SleepFormatting.compactTime(bed))"
      }
      return "Bed ~\(SleepFormatting.compactTime(bed))"
    }
    if let start = state.windowStart, let end = state.windowEnd {
      return "Window \(SleepFormatting.compactTime(start)) – \(SleepFormatting.compactTime(end))"
    }
    return "\(state.label) DreamWindow"
  }
}

private struct SleepLockScreenView: View {
  @Environment(\.activityFamily) private var activityFamily
  let context: ActivityViewContext<SleepLiveActivityAttributes>

  var body: some View {
    if activityFamily == .small {
      compactBanner
    } else {
      fullBanner
    }
  }

  private var compactBanner: some View {
    let state = context.state
    let isReached = state.isTargetReached || context.isStale
    let accent = state.isNight && !state.isSleeping
      ? LiveActivityPalette.periwinkle
      : LiveActivityPalette.moonGold

    return HStack(spacing: 8) {
      Image("LunaMoonBadge")
        .resizable()
        .scaledToFill()
        .frame(width: 28, height: 28)
        .clipShape(Circle())
        .overlay(Circle().stroke(LiveActivityPalette.moonGold.opacity(0.45), lineWidth: 1))

      VStack(alignment: .leading, spacing: 1) {
        Text(state.label)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(accent)
          .lineLimit(1)
        Text(context.attributes.babyName)
          .font(.caption2)
          .foregroundStyle(LiveActivityPalette.ivory.opacity(0.8))
          .lineLimit(1)
      }

      Spacer(minLength: 4)

      if state.isSleeping || state.isNightWake {
        Text(state.startDate, style: .timer)
          .font(.headline.bold())
          .foregroundStyle(LiveActivityPalette.ivory)
          .monospacedDigit()
          .multilineTextAlignment(.trailing)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      } else if let target = state.targetDate {
        VStack(alignment: .trailing, spacing: 1) {
          Text(SleepFormatting.compactTime(target))
            .font(.headline.bold())
            .foregroundStyle(LiveActivityPalette.ivory)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)
          if !isReached && state.startDate < target {
            Text(target, style: .timer)
              .font(.caption2.weight(.medium))
              .foregroundStyle(LiveActivityPalette.moonGold)
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.75)
          } else {
            Text("Now")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(LiveActivityPalette.moonGold)
          }
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
  }

  private var fullBanner: some View {
    let state = context.state
    let trailingGlow = state.isNight ? LiveActivityPalette.nightGlow : LiveActivityPalette.napGlow
    let awakeAccent = state.isNight ? LiveActivityPalette.periwinkle : LiveActivityPalette.moonGold

    return ZStack {
      LinearGradient(
        colors: [LiveActivityPalette.twilightNavy, Color(red: 13 / 255, green: 16 / 255, blue: 24 / 255)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      RadialGradient(
        colors: [LiveActivityPalette.moonGold.opacity(0.14), .clear],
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
            .overlay(Circle().stroke(LiveActivityPalette.moonGold.opacity(0.45), lineWidth: 1.5))

          Text(context.attributes.babyName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(LiveActivityPalette.ivory.opacity(0.88))
            .lineLimit(1)
        }
        .frame(width: 58)

        VStack(spacing: 3) {
          if state.isSleeping {
            sleepingCenter(state: state)
          } else if state.isNightWake {
            nightWakeCenter(state: state)
          } else if let target = state.targetDate {
            awakeCenter(state: state, target: target, accent: awakeAccent)
          }
        }
        .frame(maxWidth: .infinity)

        VStack(spacing: 5) {
          if state.isSleeping {
            Button(intent: EndSleepIntent(sessionID: state.sessionID?.uuidString)) {
              ZStack {
                Circle()
                  .fill(
                    LinearGradient(
                      colors: [LiveActivityPalette.moonGold, LiveActivityPalette.deepApricot],
                      startPoint: .topLeading,
                      endPoint: .bottomTrailing
                    )
                  )
                  .frame(width: 48, height: 48)
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                  .fill(LiveActivityPalette.darkEspresso)
                  .frame(width: 16, height: 16)
              }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wake \(context.attributes.babyName)")

            Text("Wake")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(LiveActivityPalette.ivory.opacity(0.82))
              .lineLimit(1)
          } else {
            Button(intent: StartSleepIntent(isNight: state.isNight)) {
              ZStack {
                Circle()
                  .fill(
                    LinearGradient(
                      colors: [LiveActivityPalette.moonGold, LiveActivityPalette.deepApricot],
                      startPoint: .topLeading,
                      endPoint: .bottomTrailing
                    )
                  )
                  .frame(width: 48, height: 48)
                Image(systemName: state.isNightWake ? "moon.stars.fill" : "moon.fill")
                  .font(.system(size: 18, weight: .semibold))
                  .foregroundStyle(LiveActivityPalette.darkEspresso)
              }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.isNightWake ? "Resume Night" : "Start \(state.label)")

            Text(state.isNightWake ? "Resume" : "Start")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(LiveActivityPalette.ivory.opacity(0.82))
              .lineLimit(1)
          }
        }
        .frame(width: 58)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 14)
    }
  }

  @ViewBuilder
  private func sleepingCenter(state: SleepLiveActivityAttributes.ContentState) -> some View {
    let isReached = state.isTargetReached || context.isStale
    HStack(spacing: 4) {
      Image(systemName: state.isNight ? "moon.stars.fill" : "moon.fill")
        .font(.caption2.weight(.semibold))
      Text(state.label)
        .font(.caption.weight(.semibold))
    }
    .foregroundStyle(LiveActivityPalette.moonGold)

    Text(state.startDate, style: .timer)
      .font(.system(size: 38, weight: .bold))
      .tracking(-1)
      .foregroundStyle(LiveActivityPalette.ivory)
      .monospacedDigit()
      .multilineTextAlignment(.center)
      .lineLimit(1)
      .minimumScaleFactor(0.75)

    if let wakeBy = state.recommendedWakeBy, let bed = state.estimatedBedtime, !state.isNight {
      Text("Cap \(SleepFormatting.compactTime(wakeBy)) · Bed ~\(SleepFormatting.compactTime(bed))")
        .font(.caption2.weight(.medium))
        .foregroundStyle(isReached ? LiveActivityPalette.moonGold : LiveActivityPalette.ivory.opacity(0.76))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    } else if let wakeBy = state.recommendedWakeBy {
      Text("Since \(SleepFormatting.compactTime(state.startDate)) · Cap \(SleepFormatting.compactTime(wakeBy))")
        .font(.caption2.weight(.medium))
        .foregroundStyle(isReached ? LiveActivityPalette.moonGold : LiveActivityPalette.ivory.opacity(0.72))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    } else if let bed = state.estimatedBedtime, !state.isNight {
      Text("Since \(SleepFormatting.compactTime(state.startDate)) · Bed ~\(SleepFormatting.compactTime(bed))")
        .font(.caption2.weight(.medium))
        .foregroundStyle(LiveActivityPalette.ivory.opacity(0.72))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    } else {
      HStack(spacing: 4) {
        Image(systemName: "moon.zzz.fill")
          .font(.caption2)
        Text("Sleeping since \(SleepFormatting.compactTime(state.startDate))")
      }
      .font(.caption2.weight(.medium))
      .foregroundStyle(LiveActivityPalette.ivory.opacity(0.72))
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.85)
    }
  }

  @ViewBuilder
  private func nightWakeCenter(state: SleepLiveActivityAttributes.ContentState) -> some View {
    HStack(spacing: 4) {
      Image(systemName: "moon.stars.fill")
        .font(.caption2.weight(.semibold))
      Text("Night wake")
        .font(.caption.weight(.semibold))
        .lineLimit(1)
    }
    .foregroundStyle(LiveActivityPalette.periwinkle)

    Text(state.startDate, style: .timer)
      .font(.system(size: 38, weight: .bold))
      .tracking(-1)
      .foregroundStyle(LiveActivityPalette.ivory)
      .monospacedDigit()
      .multilineTextAlignment(.center)
      .lineLimit(1)
      .minimumScaleFactor(0.75)

    Text("Awake since \(SleepFormatting.compactTime(state.startDate))")
      .font(.caption2.weight(.medium))
      .foregroundStyle(LiveActivityPalette.ivory.opacity(0.72))
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.85)
  }

  @ViewBuilder
  private func awakeCenter(
    state: SleepLiveActivityAttributes.ContentState,
    target: Date,
    accent: Color
  ) -> some View {
    let isReached = state.isTargetReached || context.isStale
    let suffix: String? = {
      if !state.isNight, let bed = state.estimatedBedtime {
        return "Bed ~\(SleepFormatting.compactTime(bed))"
      }
      if let start = state.windowStart, let end = state.windowEnd {
        return "\(SleepFormatting.compactTime(start))–\(SleepFormatting.compactTime(end))"
      }
      return nil
    }()

    HStack(spacing: 4) {
      Image(systemName: state.isNight ? "moon.stars.fill" : "cloud.sun.fill")
        .font(.caption2.weight(.semibold))
      Text("\(state.label) DreamWindow")
        .font(.caption.weight(.semibold))
        .lineLimit(1)
    }
    .foregroundStyle(accent)

    Text(SleepFormatting.shortTime(target))
      .font(.system(size: 36, weight: .bold))
      .tracking(-0.8)
      .foregroundStyle(LiveActivityPalette.ivory)
      .monospacedDigit()
      .lineLimit(1)
      .minimumScaleFactor(0.75)

    if !isReached && state.startDate < target {
      Group {
        if let suffix {
          Text("\(Text("in \(Text(target, style: .timer))").foregroundStyle(LiveActivityPalette.moonGold))\(Text(" · \(suffix)").foregroundStyle(LiveActivityPalette.ivory.opacity(0.72)))")
        } else {
          Text("in \(Text(target, style: .timer))")
            .foregroundStyle(LiveActivityPalette.moonGold)
        }
      }
      .font(.caption2.weight(.medium))
      .monospacedDigit()
      .multilineTextAlignment(.center)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
    } else {
      HStack(spacing: 4) {
        Text("DreamWindow now")
          .fontWeight(.semibold)
          .foregroundStyle(LiveActivityPalette.moonGold)
        if let suffix {
          Text("· \(suffix)")
            .foregroundStyle(LiveActivityPalette.ivory.opacity(0.72))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
      .font(.caption2.weight(.medium))
      .monospacedDigit()
    }
  }
}
#endif
