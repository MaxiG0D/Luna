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

          if !report.topWakeTags.isEmpty {
            wakeTagsCard(report.topWakeTags)
          }
        }
      }
      .padding(16)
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
        .font(.caption)
        .foregroundStyle(LunaColors.inkSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
      Text(value)
        .font(.title2.bold())
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
      Text(subtitle)
        .font(.caption2)
        .foregroundStyle(LunaColors.inkSecondary)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 8)
  }

  private func stretchChartCard(_ report: NightWakingReport) -> some View {
    let maxHours = max(4.0, (Double(report.nights.map(\.longestStretchMinutes).max() ?? 240) / 60.0).rounded(.up) + 1.0)
    let maxWakes = max(4.0, Double(report.nights.map(\.wakeCount).max() ?? 4))
    let nights = report.nights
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
      return indices.compactMap { idx in
        calendar.date(byAdding: .hour, value: 12, to: nights[idx].date) ?? nights[idx].date
      }
    }()

    return VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text("Longest Continuous Night Stretch")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(LunaColors.ink)
        Spacer()
        Text("Bars: stretch · Line: wakes")
          .font(.caption2)
          .foregroundStyle(LunaColors.inkSecondary)
      }

      Chart {
        ForEach(Array(nights.enumerated()), id: \.element.id) { idx, night in
          let stretchHours = Double(night.longestStretchMinutes) / 60.0
          let scaledWake = (Double(night.wakeCount) / maxWakes) * maxHours

          BarMark(
            x: .value("Night", night.date, unit: .day),
            y: .value("Hours", stretchHours),
            width: .ratio(0.62)
          )
          .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
          .foregroundStyle(idx == nights.count - 1 ? LunaColors.warm : LunaColors.night)

          LineMark(
            x: .value("Night", night.date, unit: .day),
            y: .value("Wakes", scaledWake)
          )
          .foregroundStyle(LunaColors.wake)
          .lineStyle(StrokeStyle(lineWidth: 2))

          PointMark(
            x: .value("Night", night.date, unit: .day),
            y: .value("Wakes", scaledWake)
          )
          .foregroundStyle(LunaColors.wake)
          .symbolSize(24)
        }
      }
      .chartYScale(domain: 0...maxHours)
      .modifier(OptionalNightXScale(domain: xDomain))
      .chartYAxis {
        AxisMarks(position: .leading) { value in
          AxisGridLine().foregroundStyle(LunaColors.separator.opacity(0.55))
          AxisValueLabel {
            if let h = value.as(Int.self) {
              Text("\(h)h")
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
              Text(date.formatted(.dateTime.month(.abbreviated).day()))
                .font(.caption2)
                .foregroundStyle(LunaColors.inkSecondary)
                .lineLimit(1)
                .fixedSize()
            }
          }
        }
      }
      .frame(height: 190)
    }
    .lunaCard(padding: 16)
  }

  private func wakeClusterCard(_ report: NightWakingReport) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("When Night Wakes Cluster")
        .font(.subheadline.weight(.semibold))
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
        .font(.subheadline.weight(.semibold))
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
        .font(.caption)
        .foregroundStyle(LunaColors.inkSecondary)
      Spacer()
      Text(detail)
        .font(.caption.weight(.semibold))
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

  private func wakeTagsCard(_ tags: [WakeTagFrequency]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Frequent Wake Tags")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(LunaColors.ink)

      LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
        ForEach(tags) { item in
          HStack(spacing: 6) {
            Image(systemName: item.tag.systemImage)
              .font(.caption2)
              .foregroundStyle(LunaColors.warm)
            Text(item.tag.displayName)
              .font(.caption.weight(.medium))
              .foregroundStyle(LunaColors.ink)
            Spacer()
            Text("\(item.count)")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(LunaColors.inkSecondary)
              .monospacedDigit()
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LunaColors.surfaceSubtle))
        }
      }
    }
    .lunaCard(padding: 16)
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
      content.chartXScale(domain: domain, range: .plotDimension(startPadding: 10, endPadding: 14))
    } else {
      content
    }
  }
}
