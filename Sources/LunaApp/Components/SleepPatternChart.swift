import Charts
import LunaCore
import SwiftUI

struct SleepPatternChart: View {
  let days: [DayTimeline]
  var showDayTotals: Bool = false
  var selectedDate: Date?
  var onSelectDay: ((Date) -> Void)?
  var height: CGFloat = 290

  private let calendar = Calendar.current

  var body: some View {
    let nowHour: Double = {
      let comps = calendar.dateComponents([.hour, .minute], from: .now)
      return Double(comps.hour ?? 0) + Double(comps.minute ?? 0) / 60.0
    }()

    VStack(alignment: .leading, spacing: 10) {
      Chart {
        ForEach(days) { day in
          let label = dayLabel(day.date)
          ForEach(day.segments) { seg in
            if seg.isPredicted {
              BarMark(
                x: .value("Day", label),
                yStart: .value("Start", seg.startHour),
                yEnd: .value("End", seg.endHour),
                width: .ratio(days.count > 14 ? 0.68 : 0.58)
              )
              .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
              .foregroundStyle(seg.kind == .night ? LunaColors.night.opacity(0.18) : LunaColors.warm.opacity(0.18))
            } else {
              BarMark(
                x: .value("Day", label),
                yStart: .value("Start", seg.startHour),
                yEnd: .value("End", seg.endHour),
                width: .ratio(days.count > 14 ? 0.68 : 0.58)
              )
              .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
              .foregroundStyle(color(for: seg))
              .opacity(opacity(for: day))
            }
          }

          ForEach(day.wakeNotches) { notch in
            PointMark(
              x: .value("Day", label),
              y: .value("Wake", notch.hour)
            )
            .symbol {
              Capsule()
                .fill(LunaColors.wake)
                .frame(width: days.count > 14 ? 8 : 14, height: 3.5)
            }
          }
        }

        if days.contains(where: \.isToday) {
          RuleMark(y: .value("Now", nowHour))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(LunaColors.warm.opacity(0.65))
        }
      }
      .chartYScale(domain: 24...0)
      .chartYAxis {
        AxisMarks(position: .leading, values: [0, 6, 12, 18, 24]) { value in
          AxisGridLine()
            .foregroundStyle(LunaColors.separator.opacity(0.55))
          AxisValueLabel {
            if let hour = value.as(Int.self) {
              Text(axisHourLabel(hour))
                .font(.caption2)
                .foregroundStyle(LunaColors.inkTertiary)
                .monospacedDigit()
            }
          }
        }
      }
      .chartXAxis {
        AxisMarks { value in
          AxisValueLabel {
            if let label = value.as(String.self) {
              Text(label)
                .font(.caption2.weight(label == dayLabel(.now) ? .bold : .medium))
                .foregroundStyle(label == dayLabel(.now) ? LunaColors.ink : LunaColors.inkSecondary)
            }
          }
        }
      }
      .chartOverlay { proxy in
        if let onSelectDay {
          GeometryReader { geo in
            Rectangle()
              .fill(.clear)
              .contentShape(Rectangle())
              .onTapGesture { location in
                guard let plotFrame = proxy.plotFrame else { return }
                let x = location.x - geo[plotFrame].origin.x
                if let label: String = proxy.value(atX: x),
                   let match = days.first(where: { dayLabel($0.date) == label }) {
                  onSelectDay(match.date)
                }
              }
          }
        }
      }
      .frame(height: height)

      HStack(spacing: 14) {
        legendItem(color: LunaColors.night, label: "Night")
        legendItem(color: LunaColors.nap, label: "Nap")
        legendItem(color: LunaColors.wake, label: "Wake")
        Spacer()
        if showDayTotals, let latest = days.last {
          Text("Today \(SleepFormatting.duration(minutes: latest.totalNapMinutes)) day")
            .font(.caption2)
            .foregroundStyle(LunaColors.inkSecondary)
            .monospacedDigit()
        }
      }
    }
  }

  private func color(for segment: SleepBarSegment) -> Color {
    if segment.isActive { return LunaColors.warm }
    return segment.kind == .night ? LunaColors.night : LunaColors.nap
  }

  private func opacity(for day: DayTimeline) -> Double {
    guard let selectedDate else { return 1.0 }
    return calendar.isDate(day.date, inSameDayAs: selectedDate) ? 1.0 : 0.42
  }

  private func legendItem(color: Color, label: String) -> some View {
    HStack(spacing: 5) {
      RoundedRectangle(cornerRadius: 2)
        .fill(color)
        .frame(width: 8, height: 8)
      Text(label)
        .font(.caption2)
        .foregroundStyle(LunaColors.inkSecondary)
    }
  }

  private func dayLabel(_ date: Date) -> String {
    if days.count <= 7 {
      return date.formatted(.dateTime.weekday(.narrow).day())
    }
    return date.formatted(.dateTime.day())
  }

  private func axisHourLabel(_ hour: Int) -> String {
    switch hour {
    case 0, 24: "12a"
    case 6: "6a"
    case 12: "12p"
    case 18: "6p"
    default: "\(hour)"
    }
  }
}
