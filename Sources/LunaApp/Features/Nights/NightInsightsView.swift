import Charts
import LunaCore
import SwiftUI

struct NightInsightsView: View {
  let sessions: [SleepSessionData]
  @State private var rangeDays: Int = 14

  private let calendar = Calendar.current

  var body: some View {
    let report = NightWakeAnalyzer.analyze(
      sessions: sessions,
      rangeDays: rangeDays,
      endingAt: .now,
      calendar: calendar
    )

    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Picker("Range", selection: $rangeDays) {
          Text("7D").tag(7)
          Text("14D").tag(14)
          Text("30D").tag(30)
        }
        .pickerStyle(.segmented)

        if !report.hasData {
          emptyState
        } else {
          headlineMetrics(report)
          stretchChartCard(report)

          ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
              wakeClusterCard(report)
              daytimeBalanceCard(report)
            }
            VStack(spacing: 16) {
              wakeClusterCard(report)
              daytimeBalanceCard(report)
            }
          }
        }
      }
      .padding(16)
      .padding(.bottom, 76)
      .frame(maxWidth: 960)
      .frame(maxWidth: .infinity)
    }
    .background(LunaColors.canvas.ignoresSafeArea())
    .navigationTitle("Night Waking")
  }

  private var emptyState: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("No overnight sleep yet")
        .font(.headline)
        .foregroundStyle(LunaColors.ink)
      Text("Once a few nights are logged or imported from Huckleberry, Luna will track longest stretches, wake clusters, and how daytime naps affect night waking.")
        .font(.subheadline)
        .foregroundStyle(LunaColors.inkSecondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lunaCard(padding: 18)
  }

  private func headlineMetrics(_ report: NightWakingReport) -> some View {
    HStack(alignment: .top, spacing: 0) {
      metricColumn(
        title: "Longest Stretch",
        value: SleepFormatting.duration(minutes: report.averageLongestStretchMinutes),
        subtitle: stretchDeltaText(report.longestStretchDeltaMinutes)
      )
      Divider().frame(height: 44)
      metricColumn(
        title: "Night Wakes",
        value: String(format: "%.1f", report.averageWakesPerNight),
        subtitle: wakesDeltaText(report.wakesDelta)
      )
      Divider().frame(height: 44)
      metricColumn(
        title: "Avg Day Sleep",
        value: report.averageDaySleepMinutes > 0 ? SleepFormatting.duration(minutes: report.averageDaySleepMinutes) : "—",
        subtitle: report.averageFinalWakeWindowMinutes.map { "Last WW \(SleepFormatting.duration(minutes: $0))" } ?? "Per night"
      )
    }
    .lunaCard(padding: 16)
  }

  private func metricColumn(title: String, value: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .font(LunaType.statLabel)
        .foregroundStyle(LunaColors.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
      Text(value)
        .font(LunaType.statValue)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
      Text(subtitle)
        .font(LunaType.rowSub)
        .foregroundStyle(LunaColors.inkSecondary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 8)
  }

  private func stretchChartCard(_ report: NightWakingReport) -> some View {
    let nights = report.nights
    let maxHours = max(4.0, (Double(nights.map(\.longestStretchMinutes).max() ?? 240) / 60.0).rounded(.up) + 1.0)
    let rawMaxWakes = max(4, nights.map(\.wakeCount).max() ?? 4)
    let maxWakesInt = rawMaxWakes.isMultiple(of: 2) ? rawMaxWakes : rawMaxWakes + 1
    let xDomain: ClosedRange<Date>? = {
      guard let first = nights.first?.date,
            let last = nights.last?.date,
            let end = calendar.date(byAdding: .day, value: 1, to: last),
            first < end
      else { return nil }
      return first...end
    }()
    let xTickDates: [Date] = {
      guard !nights.isEmpty else { return [] }
      let step = max(1, Int(ceil(Double(nights.count) / 5.0)))
      let indices = stride(from: nights.count - 1, through: 0, by: -step).reversed()
      return indices.map { nights[$0].date }
    }()
    let lastWakeCount = nights.last?.wakeCount ?? 0

    return VStack(alignment: .leading, spacing: 12) {
      // Top chart: Longest Continuous Stretch
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 7) {
          RoundedRectangle(cornerRadius: 2)
            .fill(LunaColors.night)
            .frame(width: 8, height: 8)
          Text("Longest Continuous Stretch")
            .font(LunaType.cardTitle)
            .foregroundStyle(LunaColors.ink)
          Spacer()
        }

        Chart {
          ForEach(Array(nights.enumerated()), id: \.element.id) { idx, night in
            let stretchHours = Double(night.longestStretchMinutes) / 60.0
            BarMark(
              x: .value("Night", night.date, unit: .day),
              y: .value("Hours", stretchHours),
              width: .ratio(0.62)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .foregroundStyle(idx == nights.count - 1 ? LunaColors.warm : LunaColors.night)
          }
        }
        .chartYScale(domain: 0...maxHours)
        .modifier(OptionalNightXScale(domain: xDomain))
        .chartYAxis {
          AxisMarks(position: .leading) { value in
            AxisGridLine().foregroundStyle(LunaColors.separator.opacity(0.5))
            AxisValueLabel {
              if let h = value.as(Int.self) {
                Text("\(h)h")
                  .font(LunaType.axisTick)
                  .foregroundStyle(LunaColors.inkTertiary)
                  .monospacedDigit()
                  .frame(width: 24, alignment: .trailing)
              }
            }
          }
        }
        .chartXAxis(.hidden)
        .frame(height: 130)
      }

      Divider()
        .background(LunaColors.separator.opacity(0.45))

      // Bottom chart: Night Wakes
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
          RoundedRectangle(cornerRadius: 2)
            .fill(LunaColors.wake)
            .frame(width: 8, height: 8)
          Text("Night Wakes")
            .font(LunaType.sectionHeader)
            .foregroundStyle(LunaColors.inkSecondary)
          Spacer()
          Text("\(lastWakeCount) last night")
            .font(LunaType.rowSub)
            .foregroundStyle(LunaColors.inkTertiary)
            .monospacedDigit()
        }

        Chart {
          ForEach(Array(nights.enumerated()), id: \.element.id) { idx, night in
            let bar = BarMark(
              x: .value("Night", night.date, unit: .day),
              y: .value("Wakes", night.wakeCount),
              width: .ratio(0.62)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .foregroundStyle(LunaColors.wake.opacity(idx == nights.count - 1 ? 1.0 : 0.72))

            if nights.count <= 14 {
              bar.annotation(position: .top, spacing: 2) {
                Text("\(night.wakeCount)")
                  .font(.system(size: 10, weight: .semibold))
                  .foregroundStyle(idx == nights.count - 1 ? LunaColors.ink : LunaColors.inkSecondary)
                  .monospacedDigit()
              }
            } else {
              bar
            }
          }
        }
        .chartYScale(domain: 0...Double(maxWakesInt + 1))
        .modifier(OptionalNightXScale(domain: xDomain))
        .chartYAxis {
          AxisMarks(position: .leading, values: [0, maxWakesInt / 2, maxWakesInt]) { value in
            AxisGridLine().foregroundStyle(LunaColors.separator.opacity(0.45))
            AxisValueLabel {
              if let w = value.as(Int.self) {
                Text("\(w)")
                  .font(LunaType.axisTick)
                  .foregroundStyle(LunaColors.inkTertiary)
                  .monospacedDigit()
                  .frame(width: 24, alignment: .trailing)
              }
            }
          }
        }
        .chartXAxis {
          AxisMarks(values: xTickDates) { value in
            AxisValueLabel(anchor: .top, collisionResolution: .greedy) {
              if let date = value.as(Date.self) {
                Text(date.formatted(.dateTime.month(.abbreviated).day()))
                  .font(LunaType.axisTick)
                  .foregroundStyle(LunaColors.inkSecondary)
                  .lineLimit(1)
                  .fixedSize()
              }
            }
          }
        }
        .frame(height: 84)
      }
    }
    .lunaCard(padding: 16)
  }

  private func wakeClusterCard(_ report: NightWakingReport) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("When Night Wakes Cluster")
        .font(LunaType.cardTitle)
        .foregroundStyle(LunaColors.ink)

      Chart(report.hourlyWakeClusters) { bucket in
        BarMark(
          x: .value("Window", bucket.label),
          y: .value("Count", bucket.count),
          width: .ratio(0.6)
        )
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .foregroundStyle(LunaColors.wake.opacity(0.35 + 0.65 * bucket.percentage))
      }
      .chartYAxis(.hidden)
      .chartXAxis {
        AxisMarks { value in
          AxisValueLabel {
            if let label = value.as(String.self) {
              Text(label)
                .font(.caption2)
                .foregroundStyle(LunaColors.inkSecondary)
            }
          }
        }
      }
      .frame(height: 130)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lunaCard(padding: 16)
  }

  private func daytimeBalanceCard(_ report: NightWakingReport) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Daytime Balance vs. Night Wakes")
        .font(LunaType.cardTitle)
        .foregroundStyle(LunaColors.ink)

      VStack(spacing: 10) {
        if let best = report.bestNightsBalance {
          balanceRow(
            title: "Calmer nights (≤2w)",
            detail: balanceSummary(best)
          )
        }
        if let rough = report.roughNightsBalance {
          Divider()
          balanceRow(
            title: "Rougher nights (3+w)",
            detail: balanceSummary(rough)
          )
        }
        if report.bestNightsBalance == nil && report.roughNightsBalance == nil {
          Text("Log daytime naps alongside nights to compare total day sleep and final wake windows.")
            .font(.caption)
            .foregroundStyle(LunaColors.inkSecondary)
        }
      }

      if let avgLastWW = report.averageFinalWakeWindowMinutes, avgLastWW < 165 {
        Text("Your average last wake window is under 2h 45m — nudging bedtime slightly later or capping the last nap can help build sleep pressure.")
          .font(.caption)
          .foregroundStyle(LunaColors.inkSecondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lunaCard(padding: 16)
  }

  private func balanceRow(title: String, detail: String) -> some View {
    HStack {
      Text(title)
        .font(LunaType.rowSub)
        .foregroundStyle(LunaColors.inkSecondary)
      Spacer()
      Text(detail)
        .font(LunaType.rowTitle)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()
    }
  }

  private func balanceSummary(_ balance: DaytimeBalanceComparison) -> String {
    let day = SleepFormatting.duration(minutes: balance.averageDaySleepMinutes)
    if let ww = balance.averageFinalWakeWindowMinutes {
      return "\(day) day · \(SleepFormatting.duration(minutes: ww)) WW"
    }
    return "\(day) day"
  }

  private func stretchDeltaText(_ delta: Int) -> String {
    if delta == 0 { return "Steady" }
    let formatted = SleepFormatting.duration(minutes: abs(delta))
    return delta > 0 ? "Up \(formatted)" : "Down \(formatted)"
  }

  private func wakesDeltaText(_ delta: Double) -> String {
    if abs(delta) < 0.1 { return "Steady avg / night" }
    return delta < 0
      ? String(format: "Down %.1f / night", abs(delta))
      : String(format: "Up %.1f / night", delta)
  }
}

private struct OptionalNightXScale: ViewModifier {
  let domain: ClosedRange<Date>?

  func body(content: Content) -> some View {
    if let domain {
      content.chartXScale(domain: domain, range: .plotDimension(startPadding: 8, endPadding: 24))
    } else {
      content
    }
  }
}
