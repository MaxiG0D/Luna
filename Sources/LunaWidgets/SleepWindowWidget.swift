import AppIntents
import LunaCore
import SwiftUI
import WidgetKit

struct SleepWindowWidgetView: View {
  let entry: LunaWidgetEntry
  @Environment(\.widgetFamily) private var family

  private let warm = Color(red: 222 / 255, green: 138 / 255, blue: 94 / 255)

  var body: some View {
    switch family {
    case .systemSmall:
      smallView
    case .systemMedium:
      mediumView
    case .accessoryCircular:
      circularView
    case .accessoryRectangular:
      rectangularView
    default:
      smallView
    }
  }

  private var smallView: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let prediction = entry.snapshot.prediction {
        if prediction.isActiveSleep, let active = prediction.activeSession {
          Text(prediction.label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(warm)
          Spacer()
          Text(active.startDate, style: .timer)
            .font(.system(.title, design: .default).bold())
            .monospacedDigit()
          Text("Sleeping")
            .font(.caption2)
            .foregroundStyle(.secondary)
        } else if prediction.isNightWake, let wakeDate = prediction.lastWakeDate {
          Text("Night wake")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Spacer()
          Text(wakeDate, style: .timer)
            .font(.system(.title, design: .default).bold())
            .monospacedDigit()
          Text("Awake since \(SleepFormatting.compactTime(wakeDate))")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        } else {
          Text("\(prediction.label) in")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Spacer()
          let mins = max(0, prediction.minutesUntilCenter(asOf: entry.date))
          Text(mins > 0 ? SleepFormatting.duration(minutes: mins) : "Now")
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(mins <= 10 ? warm : .primary)
            .monospacedDigit()
          Text("\(SleepFormatting.compactTime(prediction.windowStart)) – \(SleepFormatting.compactTime(prediction.windowEnd))")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
      } else {
        Text("Luna")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
        Spacer()
        Text("Ready")
          .font(.title3.bold())
        Text("Open app to log")
          .font(.caption2)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .containerBackground(.background, for: .widget)
  }

  private var mediumView: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let prediction = entry.snapshot.prediction {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 2) {
            if prediction.isActiveSleep, let active = prediction.activeSession {
              Text("Sleeping · \(prediction.label)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(warm)
              Text(active.startDate, style: .timer)
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
              Text("Started \(SleepFormatting.shortTime(active.startDate))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            } else if prediction.isNightWake, let wakeDate = prediction.lastWakeDate {
              Text("Night wake")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
              Text(wakeDate, style: .timer)
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
              Text("Awake since \(SleepFormatting.shortTime(wakeDate))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            } else {
              Text("\(prediction.label) DreamWindow")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
              Text(SleepFormatting.shortTime(prediction.windowCenter))
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
              let mins = prediction.minutesUntilCenter(asOf: entry.date)
              Text("\(SleepFormatting.compactTime(prediction.windowStart)) – \(SleepFormatting.compactTime(prediction.windowEnd)) · \(mins > 0 ? "in \(SleepFormatting.duration(minutes: mins))" : "now")")
                .font(.caption2)
                .foregroundStyle(warm)
                .monospacedDigit()
            }
          }

          Spacer()

          if prediction.isActiveSleep, let active = prediction.activeSession {
            Button(intent: EndSleepIntent(sessionID: active.id.uuidString)) {
              Text("End")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(warm))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
          } else if prediction.isNightWake {
            Button(intent: StartSleepIntent(isNight: true)) {
              Text("Resume")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(warm))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
          } else {
            Button(intent: StartSleepIntent(isNight: prediction.kind == .night)) {
              Text("Start")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(.primary))
                .foregroundStyle(.background)
            }
            .buttonStyle(.plain)
          }
        }

        Spacer(minLength: 0)

        HStack {
          Text("Day sleep \(SleepFormatting.duration(minutes: prediction.todayDaySleepMinutes))")
          Spacer()
          if let bedtime = prediction.estimatedBedtime {
            Text("Bedtime ~\(SleepFormatting.compactTime(bedtime))")
          } else if let report = entry.snapshot.recentReport, report.hasData {
            Text("\(String(format: "%.1f", report.averageWakesPerNight)) wakes/nt")
          }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .monospacedDigit()
      } else {
        Text("Luna")
          .font(.headline)
        Text("Open Luna to set up your baby's profile and start tracking sleep.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .containerBackground(.background, for: .widget)
  }

  private var circularView: some View {
    ZStack {
      if let prediction = entry.snapshot.prediction {
        if prediction.isActiveSleep {
          AccessoryWidgetBackground()
          Image(systemName: "moon.fill")
            .font(.title3)
        } else if prediction.isNightWake {
          AccessoryWidgetBackground()
          Image(systemName: "moon.stars.fill")
            .font(.title3)
        } else {
          let progress = min(1.0, max(0.0, prediction.progress(asOf: entry.date)))
          let mins = max(0, prediction.minutesUntilCenter(asOf: entry.date))
          Gauge(value: progress) {
            Image(systemName: "moon.fill")
          } currentValueLabel: {
            Text("\(mins)m")
              .font(.caption2.bold())
              .monospacedDigit()
          }
          .gaugeStyle(.accessoryCircularCapacity)
        }
      } else {
        AccessoryWidgetBackground()
        Image(systemName: "moon.fill")
      }
    }
    .containerBackground(.clear, for: .widget)
  }

  private var rectangularView: some View {
    VStack(alignment: .leading, spacing: 2) {
      if let prediction = entry.snapshot.prediction {
        if prediction.isActiveSleep, let active = prediction.activeSession {
          Label(prediction.label, systemImage: "moon.fill")
            .font(.caption2.weight(.semibold))
          Text(active.startDate, style: .timer)
            .font(.headline)
            .monospacedDigit()
          Text("Started \(SleepFormatting.compactTime(active.startDate))")
            .font(.caption2)
            .foregroundStyle(.secondary)
        } else if prediction.isNightWake, let wakeDate = prediction.lastWakeDate {
          Label("Night wake", systemImage: "moon.stars.fill")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
          Text(wakeDate, style: .timer)
            .font(.headline)
            .monospacedDigit()
          Text("Awake since \(SleepFormatting.compactTime(wakeDate))")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        } else {
          Text("DreamWindow · \(prediction.label)")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
          Text(SleepFormatting.shortTime(prediction.windowCenter))
            .font(.headline)
            .monospacedDigit()
          Text("Awake \(SleepFormatting.duration(minutes: prediction.awakeMinutes))")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
      } else {
        Text("Luna")
          .font(.headline)
        Text("Ready to track")
          .font(.caption2)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .containerBackground(.clear, for: .widget)
  }
}

struct SleepWindowWidget: Widget {
  let kind = "SleepWindowWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: LunaTimelineProvider()) { entry in
      SleepWindowWidgetView(entry: entry)
    }
    .configurationDisplayName("DreamWindow")
    .description("Next nap or bedtime window and live sleep timer.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
  }
}
