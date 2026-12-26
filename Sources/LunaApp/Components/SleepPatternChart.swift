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

    let xDomain: ClosedRange<Date>? = {
      guard let first = days.first?.date,
            let last = days.last?.date,
            let end = calendar.date(byAdding: .day, value: 1, to: last),
            first < end
      else { return nil }
      return first...end
    }()
    let xTickDates = tickDates()
    let use24h = SleepFormatting.uses24HourClock()

    VStack(alignment: .leading, spacing: 10) {
      Chart {
        ForEach(days) { day in
          ForEach(day.segments) { seg in
            let yStart = invertedHour(seg.endHour)
            let yEnd = invertedHour(seg.startHour)
            if yEnd > yStart {
              if seg.isPredicted {
                BarMark(
                  x: .value("Day", day.date, unit: .day),
                  yStart: .value("Start", yStart),
                  yEnd: .value("End", yEnd),
                  width: .ratio(days.count > 14 ? 0.72 : 0.58)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .foregroundStyle(seg.kind == .night ? LunaColors.night.opacity(0.18) : LunaColors.warm.opacity(0.18))
              } else {
                BarMark(
                  x: .value("Day", day.date, unit: .day),
                  yStart: .value("Start", yStart),
                  yEnd: .value("End", yEnd),
                  width: .ratio(days.count > 14 ? 0.72 : 0.58)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .foregroundStyle(color(for: seg))
                .opacity(opacity(for: day))
              }
            }
          }

          ForEach(day.wakeNotches) { notch in
            PointMark(
              x: .value("Day", day.date, unit: .day),
              y: .value("Wake", invertedHour(notch.hour))
            )
            .symbol {
              Capsule()
                .fill(LunaColors.wake)
                .frame(width: days.count > 14 ? 6 : 12, height: 3.5)
            }
          }
        }

        if days.contains(where: \.isToday) {
          RuleMark(y: .value("Now", invertedHour(nowHour)))
            .lineStyle(StrokeStyle(lineWidth: 1))
            .foregroundStyle(LunaColors.warm.opacity(0.65))
        }
      }
      .chartYScale(domain: 0.0...24.0)
      .modifier(OptionalDateXScale(domain: xDomain))
      .chartYAxis {
        AxisMarks(position: .leading, values: [0, 6, 12, 18, 24]) { value in
          AxisGridLine()
            .foregroundStyle(LunaColors.separator.opacity(0.55))
          AxisValueLabel {
            if let plotted = value.as(Int.self) {
              Text(axisHourLabel(24 - plotted, use24Hour: use24h))
                .font(.caption2)
                .foregroundStyle(LunaColors.inkTertiary)
                .monospacedDigit()
            }
          }
        }
      }
      .chartXAxis {
        AxisMarks(values: xTickDates) { value in
          AxisValueLabel(anchor: .top, collisionResolution: .greedy) {
            if let date = value.as(Date.self) {
              let isToday = calendar.isDateInToday(date)
              Text(dayAxisLabel(date))
                .font(.caption2.weight(isToday ? .bold : .medium))
                .foregroundStyle(isToday ? LunaColors.ink : LunaColors.inkSecondary)
                .lineLimit(1)
                .fixedSize()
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
                if let tappedDate: Date = proxy.value(atX: x),
                   let match = days.first(where: { calendar.isDate($0.date, inSameDayAs: tappedDate) }) {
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

  private func invertedHour(_ hour: Double) -> Double {
    max(0, min(24, 24.0 - hour))
  }

  private func tickDates() -> [Date] {
    guard !days.isEmpty else { return [] }
    let selectedIndices: [Int]
    if days.count <= 7 {
      selectedIndices = Array(days.indices)
    } else {
      let step = max(1, Int(ceil(Double(days.count) / 5.0)))
      selectedIndices = stride(from: days.count - 1, through: 0, by: -step).reversed()
    }
    return selectedIndices.compactMap { idx in
      calendar.date(byAdding: .hour, value: 12, to: days[idx].date) ?? days[idx].date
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

  private func dayAxisLabel(_ date: Date) -> String {
    if days.count <= 7 {
      return "\(date.formatted(.dateTime.weekday(.narrow))) \(date.formatted(.dateTime.day()))"
    }
    return date.formatted(.dateTime.month(.abbreviated).day())
  }

  private func axisHourLabel(_ hour: Int, use24Hour: Bool) -> String {
    if use24Hour {
      switch hour {
      case 0: "00:00"
      case 6: "06:00"
      case 12: "12:00"
      case 18: "18:00"
      case 24: "24:00"
      default: String(format: "%02d:00", hour)
      }
    } else {
      switch hour {
      case 0, 24: "12a"
      case 6: "6a"
      case 12: "12p"
      case 18: "6p"
      default: "\(hour)"
      }
    }
  }
}

private struct OptionalDateXScale: ViewModifier {
  let domain: ClosedRange<Date>?

  func body(content: Content) -> some View {
    if let domain {
      content.chartXScale(domain: domain, range: .plotDimension(startPadding: 10, endPadding: 14))
    } else {
      content
    }
  }
}
