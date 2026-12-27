import LunaCore
import SwiftUI

struct TodayView: View {
  let baby: BabyProfileData
  let prediction: SleepWindowPrediction?
  let onStartSleep: (SleepKind) -> Void
  let onEndSleep: (UUID) -> Void
  let onSaveSession: (SleepSessionData) -> Void
  let onDeleteSession: (UUID) -> Void
  let onQuickNudge: (Int) -> Void
  var forceCompactLayout: Bool = false

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @State private var editingSession: SleepSessionData?
  @State private var showNewEntrySheet = false

  private var isCompact: Bool {
    #if os(macOS)
    return forceCompactLayout
    #else
    return forceCompactLayout || horizontalSizeClass != .regular
    #endif
  }

  var body: some View {
    Group {
      if isCompact {
        ScrollView {
          focusedContent
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
      } else {
        GeometryReader { geo in
          ScrollView {
            focusedContent
              .padding(.horizontal, 24)
              .padding(.vertical, 28)
              .frame(maxWidth: 540)
              .frame(maxWidth: .infinity)
              .frame(minHeight: geo.size.height, alignment: .center)
          }
        }
      }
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

  private var focusedContent: some View {
    let nextUpSlots: [UpcomingSleepSlot] = {
      guard let prediction else { return [] }
      return prediction.isActiveSleep ? prediction.upcomingSlots : Array(prediction.upcomingSlots.dropFirst())
    }()

    return VStack(alignment: .leading, spacing: isCompact ? 16 : 18) {
      subtitleHeader
      sleepWindowHero
      if !nextUpSlots.isEmpty {
        upNextSection(slots: nextUpSlots)
      }
      if let prediction, !(prediction.isActiveSleep && prediction.kind == .night) {
        dayPaceCard(prediction: prediction)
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
        let status: String = {
          if prediction.isActiveSleep && prediction.kind == .night {
            return "Night sleep"
          } else if prediction.isActiveSleep && prediction.completedNapsToday >= prediction.targetNapCount {
            return "Bridge nap"
          } else if prediction.isActiveSleep {
            return "\(prediction.label) of \(prediction.targetNapCount)"
          } else if prediction.kind == .nap && prediction.completedNapsToday >= prediction.targetNapCount {
            return "Bridge nap"
          } else {
            return "\(min(prediction.completedNapsToday, prediction.targetNapCount)) of \(prediction.targetNapCount) naps"
          }
        }()
        Text(status)
          .font(.subheadline)
          .foregroundStyle(LunaColors.inkTertiary)
          .monospacedDigit()
      }
    }
    .padding(.horizontal, 2)
  }

  @ViewBuilder
  private var sleepWindowHero: some View {
    if let prediction, prediction.isActiveSleep, let active = prediction.activeSession {
      TimelineView(.periodic(from: active.startDate.addingTimeInterval(0.05), by: 1)) { context in
        VStack(alignment: .leading, spacing: 14) {
          activeHeroContent(prediction: prediction, session: active, now: context.date)
        }
        .lunaCard(padding: isCompact ? 18 : 22)
      }
    } else {
      TimelineView(.periodic(from: .now, by: 15)) { context in
        VStack(alignment: .leading, spacing: 14) {
          if let prediction {
            awakeHeroContent(prediction: prediction, now: context.date)
          } else {
            emptyHeroContent
          }
        }
        .lunaCard(padding: isCompact ? 18 : 22)
      }
    }
  }

  private func activeHeroContent(prediction: SleepWindowPrediction, session: SleepSessionData, now: Date) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Sleeping · \(prediction.label)")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(LunaColors.warm)
        Spacer()
        if let wakeBy = prediction.recommendedWakeBy {
          let remaining = Int(round(wakeBy.timeIntervalSince(now) / 60))
          let wakeText: String = {
            if remaining > 0 {
              return "Wake by \(SleepFormatting.compactTime(wakeBy)) · \(SleepFormatting.duration(minutes: remaining)) left"
            } else if remaining == 0 {
              return "Wake now · \(SleepFormatting.compactTime(wakeBy))"
            } else {
              return "\(SleepFormatting.duration(minutes: abs(remaining))) past wake-by"
            }
          }()
          Text(wakeText)
            .font(.caption.weight(.medium))
            .foregroundStyle(remaining < 0 ? LunaColors.warm : LunaColors.inkSecondary)
            .monospacedDigit()
        }
      }

      Text(SleepFormatting.elapsedClock(interval: session.duration(asOf: now)))
        .font(.system(size: isCompact ? 42 : 48, weight: .bold))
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
        onEndSleep(session.id)
      } label: {
        Label("End \(prediction.label)", systemImage: "sun.max.fill")
          .font(.headline)
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
          .background(Capsule().fill(LunaColors.warm))
          .contentShape(Capsule())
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

  private func awakeHeroContent(prediction: SleepWindowPrediction, now: Date) -> some View {
    let minsUntil = prediction.minutesUntilCenter(asOf: now)
    let countdownText: String = {
      if minsUntil > 1 { return "in \(SleepFormatting.duration(minutes: minsUntil))" }
      if minsUntil >= -10 { return "DreamWindow now" }
      return "\(SleepFormatting.duration(minutes: abs(minsUntil))) past"
    }()

    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("\(prediction.label) DreamWindow")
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
        .font(.system(size: isCompact ? 40 : 46, weight: .bold))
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
          .contentShape(Capsule())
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
      Text("Start a sleep session or import your Huckleberry CSV in Settings to unlock personalized DreamWindows.")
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

  private func upNextSection(slots: [UpcomingSleepSlot]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Up Next")
        .font(LunaType.sectionHeader)
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 4)

      VStack(spacing: 0) {
        ForEach(Array(slots.enumerated()), id: \.element.id) { idx, slot in
          HStack(spacing: 10) {
            Circle()
              .strokeBorder(
                slot.kind == .night ? LunaColors.night : LunaColors.warm,
                style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])
              )
              .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
              Text(slot.label)
                .font(LunaType.rowTitle)
                .foregroundStyle(LunaColors.ink)
              if let cap = slot.suggestedCapMinutes {
                Text("Cap \(SleepFormatting.duration(minutes: cap))")
                  .font(LunaType.rowSub)
                  .foregroundStyle(LunaColors.inkTertiary)
                  .monospacedDigit()
              }
            }

            Spacer()

            Text("~\(SleepFormatting.compactTime(slot.targetTime))")
              .font(LunaType.rowTime.weight(.medium))
              .foregroundStyle(LunaColors.inkSecondary)
              .monospacedDigit()
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 12)

          if idx < slots.count - 1 {
            Divider()
              .padding(.leading, 32)
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LunaColors.surface))
    }
  }

  private func dayPaceCard(prediction: SleepWindowPrediction) -> some View {
    let minGoal = prediction.daySleepGoalMinutes.lowerBound
    let maxGoal = max(1, prediction.daySleepGoalMinutes.upperBound)
    let fillFraction = min(1.0, Double(prediction.todayDaySleepMinutes) / Double(maxGoal))
    let minMarkerFraction = min(1.0, Double(minGoal) / Double(maxGoal))
    let isActiveNap = prediction.isActiveSleep && prediction.kind == .nap
    let isBridgeNap = prediction.kind == .nap && prediction.completedNapsToday >= prediction.targetNapCount
    let pillCount = isBridgeNap ? prediction.completedNapsToday + 1 : prediction.targetNapCount
    let napStatus: String = {
      if isActiveNap {
        return "\(prediction.label) active"
      } else if isBridgeNap {
        return "Bridge nap added"
      } else if prediction.completedNapsToday >= prediction.targetNapCount {
        return "All naps done"
      } else {
        return "\(prediction.completedNapsToday) of \(prediction.targetNapCount) done"
      }
    }()

    return VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text("Day sleep")
            .font(LunaType.statLabel)
            .foregroundStyle(LunaColors.inkSecondary)
          Text(SleepFormatting.duration(minutes: prediction.todayDaySleepMinutes))
            .font(LunaType.cardTitle)
            .foregroundStyle(LunaColors.ink)
            .monospacedDigit()
        }
        Spacer()
        Text("Goal \(SleepFormatting.duration(minutes: minGoal)) – \(SleepFormatting.duration(minutes: prediction.daySleepGoalMinutes.upperBound))")
          .font(LunaType.rowSub)
          .foregroundStyle(LunaColors.inkTertiary)
          .monospacedDigit()
      }

      GeometryReader { geo in
        let width = max(1, geo.size.width)
        ZStack(alignment: .leading) {
          Capsule()
            .fill(LunaColors.separator.opacity(0.45))
            .frame(height: 6)
          Capsule()
            .fill(LunaColors.nap)
            .frame(width: width * fillFraction, height: 6)
          Rectangle()
            .fill(LunaColors.inkTertiary.opacity(0.55))
            .frame(width: 2, height: 10)
            .offset(x: max(0, min(width - 2, width * minMarkerFraction - 1)))
        }
        .frame(height: 10)
      }
      .frame(height: 10)

      HStack(spacing: 8) {
        Text("Naps")
          .font(LunaType.rowSub)
          .foregroundStyle(LunaColors.inkSecondary)
        HStack(spacing: 6) {
          ForEach(0..<pillCount, id: \.self) { idx in
            let color: Color = {
              if idx < prediction.completedNapsToday {
                return LunaColors.nap
              } else if isActiveNap && idx == prediction.completedNapsToday {
                return LunaColors.warm
              } else {
                return LunaColors.separator.opacity(0.45)
              }
            }()
            Capsule()
              .fill(color)
              .frame(width: 24, height: 6)
          }
        }
        Spacer()
        Text(napStatus)
          .font(LunaType.rowSub)
          .foregroundStyle(LunaColors.inkSecondary)
          .monospacedDigit()
      }
    }
    .lunaCard(padding: 16)
  }

  private func nudgeActiveStart(session: SleepSessionData, deltaMinutes: Int, now: Date) {
    var updated = session
    let proposed = session.startDate.addingTimeInterval(TimeInterval(deltaMinutes * 60))
    updated.startDate = min(now, proposed)
    onSaveSession(updated)
  }
}
