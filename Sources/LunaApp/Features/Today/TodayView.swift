import LunaCore
import LunaStorage
import SwiftUI

struct TodayView: View {
  let baby: BabyProfileData
  let sessions: [SleepSessionData]
  let prediction: SweetSpotPrediction?
  let onStartSleep: (SleepKind) -> Void
  let onEndSleep: () -> Void
  let onSaveSession: (SleepSessionData) -> Void
  let onDeleteSession: (UUID) -> Void
  let onQuickNudge: (Int) -> Void

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var editingSession: SleepSessionData?
  @State private var showNewEntrySheet = false

  private let calendar = Calendar.current

  var body: some View {
    Group {
      #if os(macOS)
      splitLayout
      #else
      if horizontalSizeClass == .regular {
        splitLayout
      } else {
        compactLayout
      }
      #endif
    }
    .background(LunaColors.canvas.ignoresSafeArea())
    .navigationTitle("Today")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          showNewEntrySheet = true
        } label: {
          Image(systemName: "plus")
        }
        .accessibilityLabel("Log sleep manually")
      }
    }
    .sheet(item: $editingSession) { session in
      SessionEditorSheet(
        babyID: baby.id,
        existingSession: session,
        onSave: onSaveSession,
        onDelete: onDeleteSession
      )
    }
    .sheet(isPresented: $showNewEntrySheet) {
      SessionEditorSheet(
        babyID: baby.id,
        defaultKind: prediction?.kind ?? .nap,
        onSave: onSaveSession
      )
    }
  }

  private var compactLayout: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        subtitleHeader
        sweetSpotHero
        todayLogSection
        summaryFooter
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }
  }

  @ViewBuilder
  private var splitLayout: some View {
    if #available(iOS 27.1, macOS 27.1, *) {
      ArrangementView {
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            subtitleHeader
            sweetSpotHero
            todayLogSection
          }
          .padding(20)
        }
      } secondary: {
        ScrollView {
          recentPatternColumn
            .padding(20)
        }
      }
      .arrangementViewStyle(.split)
    } else {
      HStack(alignment: .top, spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 18) {
            subtitleHeader
            sweetSpotHero
            todayLogSection
          }
          .padding(20)
        }
        .frame(maxWidth: .infinity)

        Divider().background(LunaColors.separator)

        ScrollView {
          recentPatternColumn
            .padding(20)
        }
        .frame(maxWidth: .infinity)
      }
    }
  }

  private var subtitleHeader: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(baby.name.isEmpty ? baby.formattedAge(asOf: .now) : "\(baby.name) · \(baby.formattedAge(asOf: .now))")
        .font(.subheadline.weight(.medium))
        .foregroundStyle(LunaColors.inkSecondary)
      Spacer()
      if let prediction {
        Text("\(prediction.targetNapCount) naps")
          .font(.subheadline)
          .foregroundStyle(LunaColors.inkTertiary)
      }
    }
    .padding(.horizontal, 2)
  }

  private var sweetSpotHero: some View {
    TimelineView(.periodic(from: .now, by: 15)) { context in
      let now = context.date
      VStack(alignment: .leading, spacing: 14) {
        if let prediction {
          if prediction.isActiveSleep, let active = prediction.activeSession {
            activeHeroContent(prediction: prediction, session: active, now: now)
          } else {
            awakeHeroContent(prediction: prediction, now: now)
          }
        } else {
          emptyHeroContent
        }
      }
      .lunaCard(padding: 18)
    }
  }

  private func activeHeroContent(prediction: SweetSpotPrediction, session: SleepSessionData, now: Date) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Sleeping · \(prediction.label)")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(LunaColors.warm)
        Spacer()
        if let wakeBy = prediction.recommendedWakeBy {
          Text("Wake by \(SleepFormatting.compactTime(wakeBy))")
            .font(.caption.weight(.medium))
            .foregroundStyle(LunaColors.inkSecondary)
            .monospacedDigit()
        }
      }

      Text(SleepFormatting.elapsedClock(interval: session.duration(asOf: now)))
        .font(.system(size: 42, weight: .bold))
        .tracking(-1.2)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()

      Button {
        editingSession = session
      } label: {
        HStack(spacing: 5) {
          Text("Started \(SleepFormatting.compactTime(session.startDate))")
          Image(systemName: "pencil")
            .font(.caption2.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(LunaColors.surfaceSubtle))
      }
      .buttonStyle(.plain)
      .monospacedDigit()

      Button {
        onEndSleep()
      } label: {
        Label("End \(prediction.label)", systemImage: "sun.max.fill")
          .font(.headline)
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
          .background(Capsule().fill(LunaColors.warm))
      }
      .buttonStyle(.plain)
      .padding(.top, 2)

      HStack(spacing: 12) {
        Button("-10m") { nudgeActiveStart(session: session, deltaMinutes: -10, now: now) }
        Button("-5m") { nudgeActiveStart(session: session, deltaMinutes: -5, now: now) }
        Button("+5m") { nudgeActiveStart(session: session, deltaMinutes: 5, now: now) }
          .opacity(now.timeIntervalSince(session.startDate) < 60 ? 0.35 : 1)
          .disabled(now.timeIntervalSince(session.startDate) < 60)
        Spacer()
        Button {
          editingSession = session
        } label: {
          Label("Edit times", systemImage: "pencil")
            .foregroundStyle(LunaColors.warm)
        }
      }
      .font(.caption.weight(.medium))
      .foregroundStyle(LunaColors.inkSecondary)
      .buttonStyle(.plain)
      .monospacedDigit()
    }
  }

  private func awakeHeroContent(prediction: SweetSpotPrediction, now: Date) -> some View {
    let minsUntil = prediction.minutesUntilCenter(asOf: now)
    let countdownText: String = {
      if minsUntil > 1 { return "in \(SleepFormatting.duration(minutes: minsUntil))" }
      if minsUntil >= -10 { return "SweetSpot now" }
      return "\(SleepFormatting.duration(minutes: abs(minsUntil))) past"
    }()

    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("\(prediction.label) SweetSpot")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(LunaColors.inkSecondary)
        Spacer()
        if let cap = prediction.recommendedNapCapMinutes {
          Text("Cap \(SleepFormatting.duration(minutes: cap))")
            .font(.caption.weight(.medium))
            .foregroundStyle(LunaColors.inkTertiary)
            .monospacedDigit()
        }
      }

      Text(SleepFormatting.shortTime(prediction.windowCenter))
        .font(.system(size: 40, weight: .bold))
        .tracking(-1.2)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()

      HStack(spacing: 6) {
        Text("\(SleepFormatting.compactTime(prediction.windowStart)) – \(SleepFormatting.compactTime(prediction.windowEnd))")
          .foregroundStyle(LunaColors.inkSecondary)
        Text("·")
          .foregroundStyle(LunaColors.inkTertiary)
        Text(countdownText)
          .fontWeight(.semibold)
          .foregroundStyle(LunaColors.warm)
      }
      .font(.subheadline)
      .monospacedDigit()

      WakeWindowBar(prediction: prediction, now: now)
        .padding(.top, 4)

      if prediction.shortNapAdjustmentMinutes > 0 {
        Text("Shortened by \(prediction.shortNapAdjustmentMinutes)m after a short nap.")
          .font(.caption)
          .foregroundStyle(LunaColors.inkSecondary)
      }

      Button {
        onStartSleep(prediction.kind)
      } label: {
        Label("Start \(prediction.label)", systemImage: "moon.fill")
          .font(.headline)
          .foregroundStyle(LunaColors.primaryButtonInk)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
          .background(Capsule().fill(LunaColors.primaryButtonFill))
      }
      .buttonStyle(.plain)
      .padding(.top, 4)

      HStack(spacing: 12) {
        Button("-15m") { onQuickNudge(-15) }
        Button("Reset") { onQuickNudge(0) }
          .opacity(baby.sweetSpotOffsetMinutes == 0 ? 0.35 : 1)
          .disabled(baby.sweetSpotOffsetMinutes == 0)
        Button("+15m") { onQuickNudge(15) }
        Spacer()
        if baby.sweetSpotOffsetMinutes != 0 {
          Text(baby.sweetSpotOffsetMinutes > 0 ? "+\(baby.sweetSpotOffsetMinutes)m offset" : "\(baby.sweetSpotOffsetMinutes)m offset")
            .foregroundStyle(LunaColors.warm)
        }
      }
      .font(.caption.weight(.medium))
      .foregroundStyle(LunaColors.inkSecondary)
      .buttonStyle(.plain)
      .monospacedDigit()
    }
  }

  private var emptyHeroContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Ready to track")
        .font(.title2.bold())
        .foregroundStyle(LunaColors.ink)
      Text("Start a sleep session or import your Huckleberry CSV in Settings to unlock personalized SweetSpot windows.")
        .font(.subheadline)
        .foregroundStyle(LunaColors.inkSecondary)
      HStack(spacing: 10) {
        Button {
          onStartSleep(.nap)
        } label: {
          Label("Start Nap", systemImage: "moon.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LunaColors.primaryButtonInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Capsule().fill(LunaColors.primaryButtonFill))
        }
        Button {
          onStartSleep(.night)
        } label: {
          Text("Start Bedtime")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LunaColors.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Capsule().fill(LunaColors.surfaceSubtle))
        }
      }
      .buttonStyle(.plain)
    }
  }

  private var todayLogSection: some View {
    let loggedToday = sessionsForTodayDisplay()
    let upcoming = prediction?.upcomingSlots ?? []

    return VStack(alignment: .leading, spacing: 8) {
      Text("Today")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 4)

      VStack(spacing: 0) {
        if loggedToday.isEmpty && upcoming.isEmpty {
          Text("No sleep logged today yet.")
            .font(.subheadline)
            .foregroundStyle(LunaColors.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        } else {
          ForEach(Array(loggedToday.enumerated()), id: \.element.id) { idx, item in
            let session = item.session
            Button {
              editingSession = session
            } label: {
              HStack(spacing: 10) {
                Circle()
                  .fill(session.isActive ? LunaColors.warm : (session.kind == .night ? LunaColors.night : LunaColors.nap))
                  .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                  Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LunaColors.ink)
                  if !session.wakeTags.isEmpty {
                    Text(session.wakeTags.map(\.displayName).joined(separator: " · "))
                      .font(.caption2)
                      .foregroundStyle(LunaColors.inkTertiary)
                  }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                  if session.isActive {
                    Text(item.timeRange)
                      .font(.subheadline)
                      .foregroundStyle(LunaColors.warm)
                    Text(item.durationText)
                      .font(.caption)
                      .foregroundStyle(LunaColors.warm.opacity(0.85))
                  } else {
                    Text(item.timeRange)
                      .font(.subheadline)
                      .foregroundStyle(LunaColors.ink)
                    Text(item.durationText)
                      .font(.caption)
                      .foregroundStyle(LunaColors.inkSecondary)
                  }
                }
                .monospacedDigit()

                Image(systemName: "chevron.right")
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(LunaColors.inkTertiary.opacity(0.6))
              }
              .padding(.horizontal, 14)
              .padding(.vertical, 11)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if idx < loggedToday.count - 1 || !upcoming.isEmpty {
              Divider()
                .padding(.leading, 32)
            }
          }

          ForEach(Array(upcoming.enumerated()), id: \.element.id) { idx, slot in
            HStack(spacing: 10) {
              Circle()
                .strokeBorder(
                  slot.kind == .night ? LunaColors.night : LunaColors.warm,
                  style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])
                )
                .frame(width: 8, height: 8)

              Text(slot.label)
                .font(.subheadline)
                .foregroundStyle(LunaColors.inkSecondary)

              Spacer()

              Text("~\(SleepFormatting.compactTime(slot.targetTime))")
                .font(.subheadline)
                .foregroundStyle(LunaColors.inkTertiary)
                .monospacedDigit()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if idx < upcoming.count - 1 {
              Divider()
                .padding(.leading, 32)
            }
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LunaColors.surface))
    }
  }

  private var summaryFooter: some View {
    let report = NightWakeAnalyzer.analyze(sessions: sessions, rangeDays: 2, endingAt: .now, calendar: calendar)
    let latestNight = report.nights.last
    let daySleep = prediction?.todayDaySleepMinutes ?? 0

    return HStack {
      Text("Day sleep \(SleepFormatting.duration(minutes: daySleep))")
      Spacer()
      if let latestNight {
        Text("Last night · \(latestNight.wakeCount) \(latestNight.wakeCount == 1 ? "wake" : "wakes")")
      }
    }
    .font(.footnote)
    .foregroundStyle(LunaColors.inkSecondary)
    .monospacedDigit()
    .padding(.horizontal, 4)
  }

  private var recentPatternColumn: some View {
    let days = DayTimelineBuilder.buildDays(
      sessions: sessions,
      days: 7,
      endingAt: .now,
      prediction: prediction,
      calendar: calendar
    )
    let report = NightWakeAnalyzer.analyze(sessions: sessions, rangeDays: 7, endingAt: .now, calendar: calendar)

    return VStack(alignment: .leading, spacing: 14) {
      Text("Last 7 Days")
        .font(.headline)
        .foregroundStyle(LunaColors.ink)

      SleepPatternChart(days: days, showDayTotals: true, height: 320)
        .lunaCard(padding: 16)

      HStack(spacing: 0) {
        statCell(
          title: "Longest stretch",
          value: report.hasData ? SleepFormatting.duration(minutes: report.averageLongestStretchMinutes) : "—"
        )
        Divider().frame(height: 34)
        statCell(
          title: "Wakes / night",
          value: report.hasData ? String(format: "%.1f", report.averageWakesPerNight) : "—"
        )
        Divider().frame(height: 34)
        statCell(
          title: "Last WW",
          value: report.averageFinalWakeWindowMinutes.map { SleepFormatting.duration(minutes: $0) } ?? "—"
        )
      }
      .lunaCard(padding: 12)
    }
  }

  private func statCell(title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title)
        .font(.caption)
        .foregroundStyle(LunaColors.inkSecondary)
      Text(value)
        .font(.title3.weight(.semibold))
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 8)
  }

  private func nudgeActiveStart(session: SleepSessionData, deltaMinutes: Int, now: Date) {
    var updated = session
    let proposed = session.startDate.addingTimeInterval(TimeInterval(deltaMinutes * 60))
    updated.startDate = min(now, proposed)
    onSaveSession(updated)
  }

  private struct TodayRowItem: Identifiable {
    let id: UUID
    let title: String
    let timeRange: String
    let durationText: String
    let session: SleepSessionData
  }

  private func sessionsForTodayDisplay() -> [TodayRowItem] {
    let dayStart = calendar.startOfDay(for: .now)
    let eveningCutoff = calendar.date(byAdding: .hour, value: -7, to: dayStart) ?? dayStart

    let filtered = sessions
      .filter { session in
        let effectiveEnd = session.endDate ?? .now
        return effectiveEnd >= dayStart && session.startDate >= eveningCutoff
      }
      .sorted { $0.startDate < $1.startDate }

    var napCounter = 0
    return filtered.map { session in
      let title: String
      if session.kind == .night {
        title = "Night"
      } else {
        napCounter += 1
        title = "Nap \(napCounter)"
      }

      let startText = SleepFormatting.compactTime(session.startDate)
      let timeRange: String
      let durationText: String
      if let end = session.endDate {
        timeRange = "\(startText) – \(SleepFormatting.compactTime(end))"
        durationText = SleepFormatting.duration(interval: end.timeIntervalSince(session.startDate))
      } else {
        timeRange = "\(startText) – Now"
        durationText = SleepFormatting.duration(interval: session.duration(asOf: .now))
      }
      return TodayRowItem(
        id: session.id,
        title: title,
        timeRange: timeRange,
        durationText: durationText,
        session: session
      )
    }
  }
}
