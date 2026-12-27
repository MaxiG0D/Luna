import Foundation
import LunaCore
import LunaStorage
import SwiftUI
import WidgetKit

struct WatchEntry: TimelineEntry {
  let date: Date
  let snapshot: LunaSnapshot
}

struct WatchProvider: TimelineProvider {
  func placeholder(in context: Context) -> WatchEntry {
    WatchEntry(date: .now, snapshot: LunaSnapshot(baby: nil, activeSession: nil, prediction: nil, recentReport: nil))
  }

  func getSnapshot(in context: Context, completion: @escaping (WatchEntry) -> Void) {
    completion(load(at: .now))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<WatchEntry>) -> Void) {
    let now = Date()
    let next = Calendar.current.date(byAdding: .minute, value: 10, to: now) ?? now.addingTimeInterval(600)
    completion(Timeline(entries: [load(at: now)], policy: .after(next)))
  }

  private func load(at date: Date) -> WatchEntry {
    do {
      let reader = try LunaDatabase.makeReadOnlyReader()
      return WatchEntry(date: date, snapshot: try SleepRepository.fetchSnapshot(from: reader, now: date))
    } catch {
      return WatchEntry(date: date, snapshot: LunaSnapshot(baby: nil, activeSession: nil, prediction: nil, recentReport: nil))
    }
  }
}

struct WatchSleepWindowWidget: Widget {
  let kind = "WatchSleepWindowWidget"
  private let warm = Color(red: 222 / 255, green: 138 / 255, blue: 94 / 255)

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: WatchProvider()) { entry in
      WatchWidgetView(entry: entry, warm: warm)
    }
    .configurationDisplayName("Luna DreamWindow")
    .description("Next sleep window and active timer.")
    .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
  }
}

struct WatchWidgetView: View {
  let entry: WatchEntry
  let warm: Color
  @Environment(\.widgetFamily) private var family

  var body: some View {
    switch family {
    case .accessoryCircular:
      if let pred = entry.snapshot.prediction {
        if pred.isActiveSleep {
          Image(systemName: "moon.fill")
            .foregroundStyle(warm)
            .containerBackground(.clear, for: .widget)
        } else if pred.isNightWake {
          Image(systemName: "moon.stars.fill")
            .foregroundStyle(warm)
            .containerBackground(.clear, for: .widget)
        } else {
          let mins = max(0, pred.minutesUntilCenter(asOf: entry.date))
          Gauge(value: min(1, max(0, pred.progress(asOf: entry.date)))) {
            Image(systemName: "moon.fill")
          } currentValueLabel: {
            Text("\(mins)m")
              .font(.caption2.bold())
              .monospacedDigit()
          }
          .gaugeStyle(.accessoryCircularCapacity)
          .containerBackground(.clear, for: .widget)
        }
      } else {
        Image(systemName: "moon.fill")
          .containerBackground(.clear, for: .widget)
      }

    case .accessoryInline:
      if let pred = entry.snapshot.prediction {
        if pred.isActiveSleep {
          Text("Sleeping · \(pred.label)")
        } else if pred.isNightWake {
          Text("Night wake")
        } else {
          Text("\(pred.label) · \(SleepFormatting.compactTime(pred.windowCenter))")
        }
      } else {
        Text("Luna")
      }

    default:
      VStack(alignment: .leading, spacing: 2) {
        if let pred = entry.snapshot.prediction {
          Text(pred.isActiveSleep ? "Sleeping" : (pred.isNightWake ? "Night wake" : "DreamWindow"))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
          if pred.isActiveSleep, let active = pred.activeSession {
            Text(active.startDate, style: .timer)
              .font(.headline)
              .monospacedDigit()
          } else if pred.isNightWake, let wakeDate = pred.lastWakeDate {
            Text(wakeDate, style: .timer)
              .font(.headline)
              .monospacedDigit()
            Text("Awake since \(SleepFormatting.compactTime(wakeDate))")
              .font(.caption2)
              .foregroundStyle(.secondary)
              .monospacedDigit()
          } else {
            Text("\(pred.label) · \(SleepFormatting.shortTime(pred.windowCenter))")
              .font(.headline)
              .monospacedDigit()
            let mins = pred.minutesUntilCenter(asOf: entry.date)
            Text(mins > 0 ? "in \(SleepFormatting.duration(minutes: mins))" : "now")
              .font(.caption2)
              .foregroundStyle(warm)
              .monospacedDigit()
          }
        } else {
          Text("Luna")
            .font(.headline)
          Text("Open app")
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .containerBackground(.clear, for: .widget)
    }
  }
}

@main
struct LunaWatchWidgetsBundle: WidgetBundle {
  var body: some Widget {
    WatchSleepWindowWidget()
  }
}
