import LunaCore
import SwiftUI

struct SleepPatternChart: View {
  let days: [DayTimeline]
  var showDayTotals: Bool = false
  var selectedDate: Date?
  var onSelectDay: ((Date) -> Void)?
  var height: CGFloat = 290
  var previewNow: Date? = nil

  private let calendar = Calendar.current
  private let axisWidth: CGFloat = {
    #if os(macOS)
    return 46
    #else
    return 38
    #endif
  }()
  private let axisHours = [0, 3, 6, 9, 12, 15, 18, 21, 24]

  var body: some View {
    let nowHour: Double = {
      let comps = calendar.dateComponents([.hour, .minute], from: previewNow ?? .now)
      return Double(comps.hour ?? 0) + Double(comps.minute ?? 0) / 60.0
    }()
    let use24h = SleepFormatting.uses24HourClock()
    let columnSpacing: CGFloat = days.count > 14 ? 2 : 5
    let cornerRadius: CGFloat = days.count > 14 ? 2.5 : 4
    let activeDay = days.first(where: { selectedDate != nil && calendar.isDate($0.date, inSameDayAs: selectedDate!) }) ?? days.last

    VStack(alignment: .leading, spacing: 10) {
      dayHeaderStrip(activeDay: activeDay, columnSpacing: columnSpacing)

      HStack(alignment: .top, spacing: 6) {
        // Leading time gutter
        GeometryReader { _ in
          ZStack(alignment: .topTrailing) {
            ForEach(axisHours, id: \.self) { hour in
              let isMajor = hour.isMultiple(of: 6)
              let y = (CGFloat(hour) / 24.0) * height
              Text(axisHourLabel(hour, use24Hour: use24h))
                .font(LunaType.axisTick)
                .foregroundStyle(isMajor ? LunaColors.inkSecondary : LunaColors.inkTertiary.opacity(0.65))
                .monospacedDigit()
                .position(x: axisWidth / 2, y: clampedLabelY(y, totalHeight: height))
            }
          }
        }
        .frame(width: axisWidth, height: height)

        // Schedule grid + sleep columns
        GeometryReader { geo in
          let plotWidth = geo.size.width
          let plotHeight = geo.size.height

          ZStack(alignment: .topLeading) {
            // Horizontal 3-hour hairlines
            ForEach(axisHours, id: \.self) { hour in
              let isMajor = hour.isMultiple(of: 6)
              let y = (CGFloat(hour) / 24.0) * plotHeight
              Rectangle()
                .fill(LunaColors.separator.opacity(isMajor ? 0.55 : 0.28))
                .frame(height: isMajor ? 0.75 : 0.5)
                .offset(y: y)
            }

            // Day lanes and blocks
            HStack(alignment: .top, spacing: columnSpacing) {
              ForEach(Array(days.enumerated()), id: \.element.id) { idx, day in
                let isSelected = isSelectedDay(day)
                let showAlternate = !isSelected && idx.isMultiple(of: 2)

                ZStack(alignment: .top) {
                  RoundedRectangle(cornerRadius: days.count > 14 ? 3 : 6, style: .continuous)
                    .fill(
                      isSelected
                        ? LunaColors.warm.opacity(0.09)
                        : (showAlternate ? LunaColors.surfaceSubtle.opacity(0.45) : .clear)
                    )
                    .overlay {
                      if isSelected {
                        RoundedRectangle(cornerRadius: days.count > 14 ? 3 : 6, style: .continuous)
                          .stroke(LunaColors.warm.opacity(0.28), lineWidth: 1)
                      }
                    }

                  GeometryReader { colGeo in
                    let colWidth = colGeo.size.width
                    let blockInset: CGFloat = days.count > 14 ? 0.5 : 2
                    let blockWidth = max(1, colWidth - blockInset * 2)

                    ForEach(day.segments) { seg in
                      let rawY = (CGFloat(seg.startHour) / 24.0) * plotHeight
                      let rawH = (CGFloat(seg.endHour - seg.startHour) / 24.0) * plotHeight
                      let blockH = max(3, rawH)
                      let blockY = min(rawY, max(0, plotHeight - blockH))

                      if seg.isPredicted {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                          .fill(seg.kind == .night ? LunaColors.night.opacity(0.18) : LunaColors.warm.opacity(0.20))
                          .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                              .strokeBorder(
                                seg.kind == .night ? LunaColors.night.opacity(0.5) : LunaColors.warm.opacity(0.6),
                                style: StrokeStyle(lineWidth: 1, dash: [2.5, 2])
                              )
                          }
                          .frame(width: blockWidth, height: blockH)
                          .offset(x: blockInset, y: blockY)
                      } else {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                          .fill(color(for: seg))
                          .opacity(selectedDate == nil || isSelected ? 1.0 : 0.86)
                          .frame(width: blockWidth, height: blockH)
                          .offset(x: blockInset, y: blockY)
                      }
                    }

                    if day.isToday {
                      Circle()
                        .fill(LunaColors.warm)
                        .frame(width: 5, height: 5)
                        .position(x: 2.5, y: (CGFloat(nowHour) / 24.0) * plotHeight)
                    }
                  }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
              }
            }

            // "Now" horizontal line
            if days.contains(where: \.isToday) {
              Rectangle()
                .fill(LunaColors.warm.opacity(0.7))
                .frame(width: plotWidth, height: 1)
                .offset(y: (CGFloat(nowHour) / 24.0) * plotHeight)
            }
          }
          .contentShape(Rectangle())
          .gesture(
            DragGesture(minimumDistance: 0)
              .onEnded { value in
                selectDay(atX: value.location.x, inWidth: plotWidth, columnSpacing: columnSpacing)
              }
              .onChanged { value in
                if onSelectDay != nil {
                  selectDay(atX: value.location.x, inWidth: plotWidth, columnSpacing: columnSpacing)
                }
              }
          )
        }
        .frame(height: height)
      }

      HStack(spacing: 14) {
        legendSwatch(color: LunaColors.night, label: "Night")
        legendSwatch(color: LunaColors.nap, label: "Nap")
        HStack(spacing: 5) {
          Rectangle()
            .fill(LunaColors.warm)
            .frame(width: 10, height: 2)
          Text("Now")
            .font(LunaType.legend)
            .foregroundStyle(LunaColors.inkSecondary)
        }
        Spacer()
      }

      if showDayTotals, let activeDay {
        Divider()
          .background(LunaColors.separator.opacity(0.6))

        HStack(alignment: .center, spacing: 12) {
          VStack(alignment: .leading, spacing: 2) {
            Text(activeDay.isToday ? "Today" : activeDay.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
              .font(LunaType.cardTitle)
              .foregroundStyle(LunaColors.ink)
              .lineLimit(1)
              .minimumScaleFactor(0.85)
            Text("Total \(SleepFormatting.duration(minutes: activeDay.totalNapMinutes + activeDay.totalNightMinutes))")
              .font(LunaType.rowSub.weight(.medium))
              .foregroundStyle(LunaColors.inkSecondary)
              .monospacedDigit()
          }

          Spacer(minLength: 8)

          HStack(spacing: 16) {
            dayTotalStat(
              color: LunaColors.nap,
              label: "Day",
              value: SleepFormatting.duration(minutes: activeDay.totalNapMinutes)
            )
            dayTotalStat(
              color: LunaColors.night,
              label: "Night",
              value: SleepFormatting.duration(minutes: activeDay.totalNightMinutes)
            )
          }
        }
        .padding(.top, 2)
      }
    }
  }

  @ViewBuilder
  private func dayHeaderStrip(activeDay: DayTimeline?, columnSpacing: CGFloat) -> some View {
    if days.count <= 7 {
      HStack(spacing: columnSpacing) {
        ForEach(days) { day in
          let isSelected = isSelectedDay(day)
          Button {
            onSelectDay?(day.date)
          } label: {
            VStack(spacing: 1) {
              Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                .font(LunaType.dayHeaderWeekday)
                .foregroundStyle(isSelected ? .white.opacity(0.92) : (day.isToday ? LunaColors.ink : LunaColors.inkSecondary))
              Text(day.date.formatted(.dateTime.day()))
                .font(LunaType.dayHeaderNumber.weight(isSelected || day.isToday ? .bold : .semibold))
                .foregroundStyle(isSelected ? .white : (day.isToday ? LunaColors.ink : LunaColors.inkSecondary))
                .monospacedDigit()
              Circle()
                .fill(!isSelected && day.isToday ? LunaColors.warm : .clear)
                .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? LunaColors.warm : .clear)
            )
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .disabled(onSelectDay == nil)
        }
      }
      .padding(.leading, axisWidth + 6)
    } else {
      let labelIndices = multiDayTickIndices()
      VStack(alignment: .trailing, spacing: 6) {
        if let activeDay {
          HStack {
            Spacer()
            Text(activeDay.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
              .font(.caption2.weight(.semibold))
              .foregroundStyle(LunaColors.warm)
              .padding(.horizontal, 8)
              .padding(.vertical, 3)
              .background(Capsule().fill(LunaColors.warm.opacity(0.12)))
          }
        }

        GeometryReader { geo in
          let totalW = geo.size.width
          let count = max(1, days.count)
          let colW = (totalW - columnSpacing * CGFloat(count - 1)) / CGFloat(count)

          ZStack(alignment: .leading) {
            ForEach(labelIndices, id: \.self) { idx in
              let x = CGFloat(idx) * (colW + columnSpacing) + colW / 2
              let isToday = days[idx].isToday
              let clampedX = min(max(x, 20), max(20, totalW - 20))
              Text(days[idx].date.formatted(.dateTime.month(.abbreviated).day()))
                .font(LunaType.axisTick.weight(isToday ? .bold : .medium))
                .foregroundStyle(isToday ? LunaColors.ink : LunaColors.inkSecondary)
                .lineLimit(1)
                .fixedSize()
                .position(x: clampedX, y: 7)
            }
          }
        }
        .frame(height: 14)
        .padding(.leading, axisWidth + 6)
      }
    }
  }

  private func multiDayTickIndices() -> [Int] {
    guard !days.isEmpty else { return [] }
    let step = max(1, Int(ceil(Double(days.count) / 5.0)))
    return stride(from: days.count - 1, through: 0, by: -step).reversed()
  }

  private func selectDay(atX x: CGFloat, inWidth width: CGFloat, columnSpacing: CGFloat) {
    guard let onSelectDay, !days.isEmpty, width > 0 else { return }
    let step = (width + columnSpacing) / CGFloat(days.count)
    let rawIdx = Int(floor(x / max(1, step)))
    let idx = max(0, min(days.count - 1, rawIdx))
    onSelectDay(days[idx].date)
  }

  private func isSelectedDay(_ day: DayTimeline) -> Bool {
    guard let selectedDate else { return false }
    return calendar.isDate(day.date, inSameDayAs: selectedDate)
  }

  private func clampedLabelY(_ y: CGFloat, totalHeight: CGFloat) -> CGFloat {
    max(6, min(totalHeight - 6, y))
  }

  private func color(for segment: SleepBarSegment) -> Color {
    if segment.isActive { return LunaColors.warm }
    return segment.kind == .night ? LunaColors.night : LunaColors.nap
  }

  private func legendSwatch(color: Color, label: String) -> some View {
    HStack(spacing: 5) {
      RoundedRectangle(cornerRadius: 2)
        .fill(color)
        .frame(width: 8, height: 8)
      Text(label)
        .font(LunaType.legend)
        .foregroundStyle(LunaColors.inkSecondary)
    }
  }

  private func dayTotalStat(color: Color, label: String, value: String) -> some View {
    VStack(alignment: .trailing, spacing: 2) {
      HStack(spacing: 4) {
        Circle()
          .fill(color)
          .frame(width: 6, height: 6)
        Text(label)
          .font(LunaType.statLabel)
          .foregroundStyle(LunaColors.inkSecondary)
      }
      Text(value)
        .font(LunaType.statValue)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
  }

  private func axisHourLabel(_ hour: Int, use24Hour: Bool) -> String {
    if use24Hour {
      return String(format: "%02d:00", hour)
    } else {
      return switch hour {
      case 0, 24: "12a"
      case 3: "3a"
      case 6: "6a"
      case 9: "9a"
      case 12: "12p"
      case 15: "3p"
      case 18: "6p"
      case 21: "9p"
      default: "\(hour)"
      }
    }
  }
}
