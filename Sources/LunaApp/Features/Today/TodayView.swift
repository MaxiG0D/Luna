import LunaCore
import SwiftUI

struct TodayView: View {
  let baby: BabyProfileData
  let prediction: SleepWindowPrediction?
  var sessions: [SleepSessionData] = []
  let onStartSleep: (SleepKind) -> Void
  let onEndSleep: (UUID) -> Void
  let onSaveSession: (SleepSessionData) -> Void
  let onDeleteSession: (UUID) -> Void
  let onQuickNudge: (Int) -> Void
  var forceCompactLayout: Bool = false
  var previewNow: Date? = nil

  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.colorScheme) private var colorScheme
  @State private var editingSession: SleepSessionData?
  @State private var showNewEntrySheet = false

  private var isCompact: Bool {
    #if os(macOS)
    return forceCompactLayout
    #else
    return forceCompactLayout || horizontalSizeClass != .regular
    #endif
  }

  private enum HeroMood {
    case activeNight
    case nightWake
    case activeNap
    case awakeBedtime
    case awakeNap
    case empty
  }

  private var heroMood: HeroMood {
    guard let prediction else { return .empty }
    if prediction.isActiveSleep {
      return prediction.kind == .night ? .activeNight : .activeNap
    }
    if prediction.isNightWake {
      return .nightWake
    }
    return prediction.kind == .night ? .awakeBedtime : .awakeNap
  }

  var body: some View {
    ZStack(alignment: .top) {
      LunaColors.canvas.ignoresSafeArea()
      ambientBackdrop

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
    }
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

  private var ambientBackdrop: some View {
    let isDark = colorScheme == .dark
    let (primaryColor, primaryOpacity, secondaryColor, secondaryOpacity): (Color, Double, Color, Double) = {
      switch heroMood {
      case .activeNight, .nightWake:
        return (
          Color(red: 78 / 255, green: 108 / 255, blue: 176 / 255),
          isDark ? 0.24 : 0.11,
          LunaColors.moonGold,
          isDark ? 0.08 : 0.06
        )
      case .activeNap:
        return (
          LunaColors.nap,
          isDark ? 0.20 : 0.10,
          LunaColors.moonGold,
          isDark ? 0.07 : 0.05
        )
      case .awakeBedtime:
        return (
          LunaColors.periwinkle,
          isDark ? 0.18 : 0.10,
          LunaColors.moonGold,
          isDark ? 0.07 : 0.05
        )
      case .awakeNap, .empty:
        return (
          LunaColors.moonGold,
          isDark ? 0.14 : 0.09,
          LunaColors.nap,
          isDark ? 0.07 : 0.05
        )
      }
    }()

    return ZStack {
      RadialGradient(
        colors: [primaryColor.opacity(primaryOpacity), .clear],
        center: UnitPoint(x: 0.5, y: 0.08),
        startRadius: 12,
        endRadius: 270
      )
      RadialGradient(
        colors: [secondaryColor.opacity(secondaryOpacity), .clear],
        center: UnitPoint(x: 0.84, y: 0.26),
        startRadius: 8,
        endRadius: 190
      )
    }
    .frame(height: 360)
    .ignoresSafeArea(edges: [.top, .horizontal])
    .allowsHitTesting(false)
  }

  private var focusedContent: some View {
    let nextUpSlots: [UpcomingSleepSlot] = {
      guard let prediction else { return [] }
      return prediction.isActiveSleep ? prediction.upcomingSlots : Array(prediction.upcomingSlots.dropFirst())
    }()

    return VStack(alignment: .leading, spacing: isCompact ? 16 : 18) {
      subtitleHeader
      sleepWindowHero
      if let prediction, prediction.isActiveSleep, prediction.kind == .night, let active = prediction.activeSession {
        tonightSummaryCard(activeSession: active)
      } else if let prediction, prediction.isNightWake, let lastNight = prediction.lastCompletedSession {
        tonightSummaryCard(
          summary: NightWakeAnalyzer.currentNightSummary(
            sessions: sessions,
            lastNightSession: lastNight
          )
        )
      }
      if !nextUpSlots.isEmpty {
        upNextSection(slots: nextUpSlots)
      }
      if let prediction {
        let isNightContext = prediction.isNightWake || (prediction.isActiveSleep && prediction.kind == .night)
        if !isNightContext || prediction.todayDaySleepMinutes > 0 {
          dayPaceCard(
            prediction: prediction,
            title: isNightContext ? "Today's day sleep" : "Day sleep"
          )
        }
      }
    }
  }

  private var subtitleHeader: some View {
    HStack(alignment: .center, spacing: 10) {
      Text(baby.name.isEmpty ? baby.formattedAge(asOf: previewNow ?? .now) : "\(baby.name) · \(baby.formattedAge(asOf: previewNow ?? .now))")
        .font(.subheadline.weight(.medium))
        .foregroundStyle(LunaColors.inkSecondary)

      Spacer()

      if let prediction {
        let (icon, status, tint): (String, String, Color) = {
          if prediction.isActiveSleep && prediction.kind == .night {
            return ("moon.stars.fill", "Night sleep", LunaColors.periwinkle)
          } else if prediction.isNightWake {
            return ("moon.stars.fill", "Night wake", LunaColors.periwinkle)
          } else if prediction.isActiveSleep && prediction.completedNapsToday >= prediction.targetNapCount {
            return ("moon.fill", "Bridge nap", LunaColors.moonGold)
          } else if prediction.isActiveSleep {
            return ("moon.fill", "\(prediction.label) of \(prediction.targetNapCount)", LunaColors.moonGold)
          } else if prediction.kind == .nap && prediction.completedNapsToday >= prediction.targetNapCount {
            return ("cloud.sun.fill", "Bridge nap", LunaColors.warm)
          } else {
            return ("cloud.sun.fill", "\(min(prediction.completedNapsToday, prediction.targetNapCount)) of \(prediction.targetNapCount) naps", LunaColors.inkSecondary)
          }
        }()

        HStack(spacing: 5) {
          Image(systemName: icon)
            .font(.system(size: 10, weight: .semibold))
          Text(status)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
          Capsule()
            .fill(tint.opacity(colorScheme == .dark ? 0.14 : 0.11))
        )
        .overlay(
          Capsule()
            .stroke(tint.opacity(colorScheme == .dark ? 0.24 : 0.18), lineWidth: 0.75)
        )
      }
    }
    .padding(.horizontal, 2)
  }

  @ViewBuilder
  private var sleepWindowHero: some View {
    if let prediction, prediction.isActiveSleep, let active = prediction.activeSession {
      activeHeroContent(prediction: prediction, session: active)
        .padding(isCompact ? 20 : 24)
        .background(heroCardSurface)
    } else if let prediction, prediction.isNightWake {
      nightWakeHeroContent(prediction: prediction)
        .padding(isCompact ? 20 : 24)
        .background(heroCardSurface)
    } else {
      TimelineView(.periodic(from: .now, by: 15)) { context in
        VStack(alignment: .leading, spacing: 14) {
          if let prediction {
            awakeHeroContent(prediction: prediction, now: previewNow ?? context.date)
          } else {
            emptyHeroContent
          }
        }
        .padding(isCompact ? 20 : 24)
        .background(heroCardSurface)
      }
    }
  }

  private var heroCardSurface: some View {
    let isDark = colorScheme == .dark
    let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    let gradientColors: [Color] = {
      switch (heroMood, isDark) {
      case (.activeNight, true), (.nightWake, true):
        return [Color(red: 22 / 255, green: 27 / 255, blue: 42 / 255), Color(red: 14 / 255, green: 16 / 255, blue: 22 / 255)]
      case (.activeNight, false), (.nightWake, false):
        return [Color(red: 245 / 255, green: 247 / 255, blue: 252 / 255), Color.white]
      case (.activeNap, true):
        return [Color(red: 19 / 255, green: 29 / 255, blue: 34 / 255), Color(red: 15 / 255, green: 17 / 255, blue: 20 / 255)]
      case (.activeNap, false):
        return [Color(red: 243 / 255, green: 249 / 255, blue: 251 / 255), Color.white]
      case (.awakeBedtime, true):
        return [Color(red: 22 / 255, green: 25 / 255, blue: 36 / 255), Color(red: 16 / 255, green: 16 / 255, blue: 19 / 255)]
      case (.awakeBedtime, false):
        return [Color(red: 246 / 255, green: 247 / 255, blue: 251 / 255), Color.white]
      case (.awakeNap, true), (.empty, true):
        return [Color(red: 29 / 255, green: 23 / 255, blue: 20 / 255), Color(red: 18 / 255, green: 17 / 255, blue: 19 / 255)]
      case (.awakeNap, false), (.empty, false):
        return [Color(red: 253 / 255, green: 248 / 255, blue: 242 / 255), Color.white]
      }
    }()

    let auraColor: Color = {
      switch heroMood {
      case .activeNight, .nightWake: return LunaColors.periwinkle
      case .activeNap: return LunaColors.nap
      case .awakeBedtime: return LunaColors.periwinkle
      case .awakeNap, .empty: return LunaColors.moonGold
      }
    }()

    let rimGradient = LinearGradient(
      colors: isDark
        ? [Color.white.opacity(0.15), Color.white.opacity(0.03)]
        : [Color.black.opacity(0.06), Color.black.opacity(0.03)],
      startPoint: .top,
      endPoint: .bottom
    )

    return ZStack {
      shape.fill(
        LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
      )

      RadialGradient(
        colors: [auraColor.opacity(isDark ? 0.16 : 0.11), .clear],
        center: UnitPoint(x: 0.5, y: 0.14),
        startRadius: 10,
        endRadius: 190
      )

      if isDark && (heroMood == .activeNight || heroMood == .nightWake) {
        starFieldOverlay
      }
    }
    .clipShape(shape)
    .overlay(shape.stroke(rimGradient, lineWidth: 1))
    .shadow(color: isDark ? .clear : Color.black.opacity(0.05), radius: 18, x: 0, y: 8)
  }

  private var starFieldOverlay: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let h = geo.size.height
      let stars: [(CGFloat, CGFloat, CGFloat, Double)] = [
        (0.11, 0.14, 2.5, 0.42),
        (0.21, 0.28, 1.8, 0.28),
        (0.86, 0.12, 2.8, 0.48),
        (0.77, 0.26, 2.0, 0.30),
        (0.91, 0.34, 1.8, 0.22),
      ]
      ForEach(Array(stars.enumerated()), id: \.offset) { _, star in
        Circle()
          .fill(Color(red: 244 / 255, green: 235 / 255, blue: 215 / 255).opacity(star.3))
          .frame(width: star.2, height: star.2)
          .position(x: w * star.0, y: h * star.1)
      }
    }
    .allowsHitTesting(false)
  }

  private func activeHeroContent(prediction: SleepWindowPrediction, session: SleepSessionData) -> some View {
    let accent = prediction.kind == .night ? LunaColors.periwinkle : LunaColors.moonGold
    let isDark = colorScheme == .dark

    return VStack(spacing: 14) {
      MoonMedallion(
        ringColor: accent,
        size: isCompact ? 68 : 74
      )
      .padding(.top, 2)

      HStack(spacing: 5) {
        Image(systemName: prediction.kind == .night ? "moon.stars.fill" : "moon.fill")
          .font(.caption2.weight(.semibold))
        Text("Sleeping · \(prediction.label)")
          .font(.footnote.weight(.semibold))
      }
      .foregroundStyle(accent)
      .padding(.horizontal, 12)
      .padding(.vertical, 5)
      .background(Capsule().fill(accent.opacity(isDark ? 0.14 : 0.12)))

      TimelineView(.periodic(from: session.startDate.addingTimeInterval(0.05), by: 1)) { context in
        Text(SleepFormatting.elapsedClock(interval: session.duration(asOf: previewNow ?? context.date)))
          .font(.system(size: isCompact ? 54 : 60, weight: .bold))
          .tracking(-1.6)
          .foregroundStyle(LunaColors.ink)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }

      HStack(spacing: 8) {
        Button {
          editingSession = session
        } label: {
          HStack(spacing: 5) {
            Text("Started \(SleepFormatting.compactTime(session.startDate))")
            Image(systemName: "pencil")
              .font(.caption2.weight(.semibold))
          }
          .font(.caption.weight(.semibold))
          .foregroundStyle(LunaColors.inkSecondary)
          .padding(.horizontal, 11)
          .padding(.vertical, 6)
          .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1)))
          .overlay(Capsule().stroke(LunaColors.cardBorder.opacity(isDark ? 0.08 : 0.05), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .monospacedDigit()

        if let wakeBy = prediction.recommendedWakeBy {
          TimelineView(.periodic(from: session.startDate.addingTimeInterval(0.05), by: 15)) { context in
            let remaining = Int(round(wakeBy.timeIntervalSince(previewNow ?? context.date) / 60))
            let wakeText: String = {
              if remaining > 0 {
                return "Wake by \(SleepFormatting.compactTime(wakeBy)) · \(SleepFormatting.duration(minutes: remaining))"
              } else if remaining == 0 {
                return "Wake now · \(SleepFormatting.compactTime(wakeBy))"
              } else {
                return "\(SleepFormatting.duration(minutes: abs(remaining))) past cap"
              }
            }()
            let capColor = remaining <= 0 ? LunaColors.moonGold : LunaColors.inkSecondary
            Text(wakeText)
              .font(.caption.weight(.semibold))
              .foregroundStyle(capColor)
              .padding(.horizontal, 11)
              .padding(.vertical, 6)
              .background(
                Capsule().fill(remaining <= 0 ? LunaColors.moonGold.opacity(0.16) : LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1))
              )
              .overlay(
                Capsule().stroke(
                  remaining <= 0 ? LunaColors.moonGold.opacity(0.32) : LunaColors.cardBorder.opacity(isDark ? 0.08 : 0.05),
                  lineWidth: 0.75
                )
              )
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
        }
      }

      Button {
        onEndSleep(session.id)
      } label: {
        Label("End \(prediction.label)", systemImage: "sun.max.fill")
          .font(.headline)
          .foregroundStyle(LunaColors.warmCTAInk)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 15)
          .background(
            Capsule().fill(
              LinearGradient(
                colors: [LunaColors.moonGold, LunaColors.deepApricot],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
          )
          .shadow(color: LunaColors.deepApricot.opacity(isDark ? 0.34 : 0.28), radius: 12, x: 0, y: 5)
          .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .padding(.top, 4)

      TimelineView(.periodic(from: session.startDate.addingTimeInterval(0.05), by: 15)) { context in
        HStack(spacing: 8) {
          nudgeChip("-10m") { nudgeActiveStart(session: session, deltaMinutes: -10, now: .now) }
          nudgeChip("-5m") { nudgeActiveStart(session: session, deltaMinutes: -5, now: .now) }
          nudgeChip("+5m", isDisabled: (previewNow ?? context.date).timeIntervalSince(session.startDate) < 60) {
            nudgeActiveStart(session: session, deltaMinutes: 5, now: .now)
          }

          Spacer()

          Button {
            editingSession = session
          } label: {
            Label("Edit times", systemImage: "pencil")
              .font(.caption.weight(.semibold))
              .foregroundStyle(LunaColors.warm)
              .padding(.horizontal, 11)
              .padding(.vertical, 7)
              .background(Capsule().fill(LunaColors.warm.opacity(isDark ? 0.14 : 0.11)))
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
        }
        .monospacedDigit()
        .padding(.top, 2)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func nightWakeHeroContent(prediction: SleepWindowPrediction) -> some View {
    let accent = LunaColors.periwinkle
    let isDark = colorScheme == .dark
    let wakeDate = prediction.lastWakeDate ?? .now

    return VStack(spacing: 14) {
      MoonMedallion(
        ringColor: accent,
        size: isCompact ? 68 : 74
      )
      .padding(.top, 2)

      HStack(spacing: 5) {
        Image(systemName: "moon.stars.fill")
          .font(.caption2.weight(.semibold))
        Text("Night wake")
          .font(.footnote.weight(.semibold))
      }
      .foregroundStyle(accent)
      .padding(.horizontal, 12)
      .padding(.vertical, 5)
      .background(Capsule().fill(accent.opacity(isDark ? 0.14 : 0.12)))

      TimelineView(.periodic(from: wakeDate.addingTimeInterval(0.05), by: 1)) { context in
        Text(SleepFormatting.elapsedClock(interval: max(0, (previewNow ?? context.date).timeIntervalSince(wakeDate))))
          .font(.system(size: isCompact ? 54 : 60, weight: .bold))
          .tracking(-1.6)
          .foregroundStyle(LunaColors.ink)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }

      if let lastSession = prediction.lastCompletedSession {
        Button {
          editingSession = lastSession
        } label: {
          HStack(spacing: 5) {
            Text("Woke \(SleepFormatting.compactTime(wakeDate))")
            Image(systemName: "pencil")
              .font(.caption2.weight(.semibold))
          }
          .font(.caption.weight(.semibold))
          .foregroundStyle(LunaColors.inkSecondary)
          .padding(.horizontal, 11)
          .padding(.vertical, 6)
          .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1)))
          .overlay(Capsule().stroke(LunaColors.cardBorder.opacity(isDark ? 0.08 : 0.05), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .monospacedDigit()
      } else {
        Text("Woke \(SleepFormatting.compactTime(wakeDate))")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LunaColors.inkSecondary)
          .padding(.horizontal, 11)
          .padding(.vertical, 6)
          .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1)))
          .overlay(Capsule().stroke(LunaColors.cardBorder.opacity(isDark ? 0.08 : 0.05), lineWidth: 0.75))
          .monospacedDigit()
      }

      Button {
        onStartSleep(.night)
      } label: {
        Label("Resume Night", systemImage: "moon.stars.fill")
          .font(.headline)
          .foregroundStyle(LunaColors.warmCTAInk)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 15)
          .background(
            Capsule().fill(
              LinearGradient(
                colors: [LunaColors.moonGold, LunaColors.deepApricot],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              )
            )
          )
          .shadow(color: LunaColors.deepApricot.opacity(isDark ? 0.34 : 0.28), radius: 12, x: 0, y: 5)
          .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .padding(.top, 4)

      if let lastSession = prediction.lastCompletedSession {
        TimelineView(.periodic(from: wakeDate.addingTimeInterval(0.05), by: 15)) { context in
          HStack(spacing: 8) {
            nudgeChip("-10m") { nudgeWakeEnd(session: lastSession, deltaMinutes: -10, now: .now) }
            nudgeChip("-5m") { nudgeWakeEnd(session: lastSession, deltaMinutes: -5, now: .now) }
            nudgeChip("+5m", isDisabled: (previewNow ?? context.date).timeIntervalSince(wakeDate) < 60) {
              nudgeWakeEnd(session: lastSession, deltaMinutes: 5, now: .now)
            }

            Spacer()

            Button {
              editingSession = lastSession
            } label: {
              Label("Edit wake", systemImage: "pencil")
                .font(.caption.weight(.semibold))
                .foregroundStyle(LunaColors.warm)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(LunaColors.warm.opacity(isDark ? 0.14 : 0.11)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
          }
          .monospacedDigit()
          .padding(.top, 2)
        }
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func awakeHeroContent(prediction: SleepWindowPrediction, now: Date) -> some View {
    let isDark = colorScheme == .dark
    let accent = prediction.kind == .night ? LunaColors.periwinkle : LunaColors.moonGold
    let minsUntil = prediction.minutesUntilCenter(asOf: now)
    let countdownText: String = {
      if minsUntil > 1 { return "in \(SleepFormatting.duration(minutes: minsUntil))" }
      if minsUntil >= -10 { return "DreamWindow now" }
      return "\(SleepFormatting.duration(minutes: abs(minsUntil))) past"
    }()

    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        Image("LunaMoonBadge")
          .resizable()
          .scaledToFill()
          .frame(width: 36, height: 36)
          .clipShape(Circle())
          .overlay(Circle().stroke(accent.opacity(isDark ? 0.48 : 0.36), lineWidth: 1.2))

        HStack(spacing: 5) {
          Image(systemName: prediction.kind == .night ? "moon.stars.fill" : "cloud.sun.fill")
            .font(.caption2.weight(.semibold))
          Text("\(prediction.label) DreamWindow")
            .font(.footnote.weight(.semibold))
        }
        .foregroundStyle(accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(accent.opacity(isDark ? 0.14 : 0.11)))

        Spacer()

        if let cap = prediction.recommendedNapCapMinutes {
          Text("Cap \(SleepFormatting.duration(minutes: cap))")
            .font(.caption.weight(.semibold))
            .foregroundStyle(LunaColors.inkSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1)))
            .monospacedDigit()
        }
      }

      Text(SleepFormatting.shortTime(prediction.windowCenter))
        .font(.system(size: isCompact ? 48 : 52, weight: .bold))
        .tracking(-1.4)
        .foregroundStyle(LunaColors.ink)
        .monospacedDigit()

      HStack(spacing: 8) {
        Text(countdownText)
          .font(.caption.weight(.semibold))
          .foregroundStyle(LunaColors.warm)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(Capsule().fill(LunaColors.warm.opacity(isDark ? 0.16 : 0.12)))

        Text("\(SleepFormatting.compactTime(prediction.windowStart)) – \(SleepFormatting.compactTime(prediction.windowEnd))")
          .font(.subheadline.weight(.medium))
          .foregroundStyle(LunaColors.inkSecondary)
      }
      .monospacedDigit()

      WakeWindowBar(prediction: prediction, now: now)
        .padding(.top, 4)

      if prediction.shortNapAdjustmentMinutes > 0 {
        HStack(spacing: 5) {
          Image(systemName: "arrow.down.right")
            .font(.caption2.weight(.semibold))
          Text("Shortened by \(prediction.shortNapAdjustmentMinutes)m after a short nap.")
            .font(.caption.weight(.medium))
        }
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.85 : 1)))
      }

      Button {
        onStartSleep(prediction.kind)
      } label: {
        Label("Start \(prediction.label)", systemImage: "moon.fill")
          .font(.headline)
          .foregroundStyle(isDark ? LunaColors.warmCTAInk : LunaColors.primaryButtonInk)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 15)
          .background(
            Capsule().fill(
              isDark
                ? LinearGradient(
                    colors: [LunaColors.moonGold, LunaColors.deepApricot],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                  )
                : LinearGradient(
                    colors: [LunaColors.primaryButtonFill, LunaColors.primaryButtonFill],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                  )
            )
          )
          .shadow(color: (isDark ? LunaColors.deepApricot : Color.black).opacity(isDark ? 0.30 : 0.14), radius: 12, x: 0, y: 5)
          .contentShape(Capsule())
      }
      .buttonStyle(.plain)
      .padding(.top, 4)

      HStack(spacing: 8) {
        nudgeChip("-15m") { onQuickNudge(-15) }
        nudgeChip("Reset", isDisabled: baby.sweetSpotOffsetMinutes == 0) { onQuickNudge(0) }
        nudgeChip("+15m") { onQuickNudge(15) }
        Spacer()
        if baby.sweetSpotOffsetMinutes != 0 {
          Text(baby.sweetSpotOffsetMinutes > 0 ? "+\(baby.sweetSpotOffsetMinutes)m offset" : "\(baby.sweetSpotOffsetMinutes)m offset")
            .font(.caption.weight(.semibold))
            .foregroundStyle(LunaColors.warm)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(LunaColors.warm.opacity(isDark ? 0.14 : 0.11)))
        }
      }
      .monospacedDigit()
    }
  }

  private func nudgeChip(_ title: String, isDisabled: Bool = false, action: @escaping () -> Void) -> some View {
    let isDark = colorScheme == .dark
    return Button(action: action) {
      Text(title)
        .font(.caption.weight(.semibold))
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule().fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.90 : 1)))
        .overlay(Capsule().stroke(LunaColors.cardBorder.opacity(isDark ? 0.08 : 0.05), lineWidth: 0.75))
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .opacity(isDisabled ? 0.35 : 1)
    .disabled(isDisabled)
  }

  private var emptyHeroContent: some View {
    VStack(spacing: 14) {
      MoonMedallion(ringColor: LunaColors.moonGold, size: 64)
        .padding(.top, 2)

      Text("Ready to track")
        .font(.title2.bold())
        .foregroundStyle(LunaColors.ink)
      Text("Start a sleep session or import your Huckleberry CSV in Settings to unlock personalized DreamWindows.")
        .font(.subheadline)
        .foregroundStyle(LunaColors.inkSecondary)
        .multilineTextAlignment(.center)
      HStack(spacing: 10) {
        Button {
          onStartSleep(.nap)
        } label: {
          Label("Start Nap", systemImage: "moon.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LunaColors.warmCTAInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
              Capsule().fill(
                LinearGradient(
                  colors: [LunaColors.moonGold, LunaColors.deepApricot],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                )
              )
            )
        }
        Button {
          onStartSleep(.night)
        } label: {
          Text("Start Bedtime")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LunaColors.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Capsule().fill(LunaColors.surfaceSubtle))
            .overlay(Capsule().stroke(LunaColors.cardBorder.opacity(colorScheme == .dark ? 0.08 : 0.06), lineWidth: 0.75))
        }
      }
      .buttonStyle(.plain)
      .padding(.top, 2)
    }
    .frame(maxWidth: .infinity)
  }

  private func tonightSummaryCard(activeSession: SleepSessionData) -> some View {
    TimelineView(.periodic(from: activeSession.startDate.addingTimeInterval(0.05), by: 30)) { ctx in
      let summary = NightWakeAnalyzer.currentNightSummary(
        sessions: sessions,
        activeSession: activeSession,
        now: previewNow ?? ctx.date
      )
      tonightSummaryCard(summary: summary)
    }
  }

  private func tonightSummaryCard(summary: ActiveNightSummary) -> some View {
    let isDark = colorScheme == .dark
    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 6) {
        Image(systemName: "moon.stars.fill")
          .font(.caption.weight(.semibold))
          .foregroundStyle(LunaColors.periwinkle)
        Text("Tonight")
          .font(LunaType.cardTitle)
          .foregroundStyle(LunaColors.ink)
        Spacer()
        Text("Total \(SleepFormatting.duration(interval: summary.totalAsleepInterval))")
          .font(LunaType.rowSub.weight(.medium))
          .foregroundStyle(LunaColors.inkSecondary)
          .monospacedDigit()
      }

      HStack(spacing: 10) {
        tonightStatTile(
          label: "Bedtime",
          value: SleepFormatting.compactTime(summary.bedtimeStart),
          tint: LunaColors.periwinkle
        )
        tonightStatTile(
          label: "Wakes",
          value: "\(summary.wakeCount)",
          tint: summary.wakeCount > 0 ? LunaColors.wake : LunaColors.nap
        )
        tonightStatTile(
          label: "Longest",
          value: SleepFormatting.duration(interval: summary.longestStretchInterval),
          tint: LunaColors.moonGold
        )
      }
    }
    .padding(16)
    .background(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .fill(LunaColors.surface)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(LunaColors.cardBorder.opacity(isDark ? 0.07 : 0.05), lineWidth: 1)
    )
  }

  private func tonightStatTile(label: String, value: String, tint: Color) -> some View {
    let isDark = colorScheme == .dark
    return VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 4) {
        Circle()
          .fill(tint)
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
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: 13, style: .continuous)
        .fill(LunaColors.surfaceSubtle.opacity(isDark ? 0.72 : 0.90))
    )
  }

  private func upNextSection(slots: [UpcomingSleepSlot]) -> some View {
    let isDark = colorScheme == .dark
    return VStack(alignment: .leading, spacing: 8) {
      Text("Up Next")
        .font(LunaType.sectionHeader)
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 4)

      VStack(spacing: 0) {
        ForEach(Array(slots.enumerated()), id: \.element.id) { idx, slot in
          let slotTint = slot.kind == .night ? LunaColors.periwinkle : LunaColors.warm
          let slotIcon = slot.kind == .night ? "moon.stars.fill" : "cloud.sun.fill"

          HStack(spacing: 12) {
            Image(systemName: slotIcon)
              .font(.system(size: 11, weight: .semibold))
              .foregroundStyle(slotTint)
              .frame(width: 26, height: 26)
              .background(Circle().fill(slotTint.opacity(isDark ? 0.16 : 0.12)))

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
              .font(LunaType.rowTime.weight(.semibold))
              .foregroundStyle(LunaColors.inkSecondary)
              .monospacedDigit()
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 12)

          if idx < slots.count - 1 {
            Divider()
              .padding(.leading, 52)
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(LunaColors.surface))
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(LunaColors.cardBorder.opacity(isDark ? 0.07 : 0.05), lineWidth: 1)
      )
    }
  }

  private func dayPaceCard(prediction: SleepWindowPrediction, title: String) -> some View {
    let minGoal = prediction.daySleepGoalMinutes.lowerBound
    let maxGoal = max(1, prediction.daySleepGoalMinutes.upperBound)
    let fillFraction = min(1.0, Double(prediction.todayDaySleepMinutes) / Double(maxGoal))
    let minMarkerFraction = min(1.0, Double(minGoal) / Double(maxGoal))
    let isActiveNap = prediction.isActiveSleep && prediction.kind == .nap
    let isActiveNight = prediction.isActiveSleep && prediction.kind == .night
    let isBridgeNap = !isActiveNight && prediction.kind == .nap && prediction.completedNapsToday >= prediction.targetNapCount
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
          Text(title)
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

  private func nudgeWakeEnd(session: SleepSessionData, deltaMinutes: Int, now: Date) {
    var updated = session
    let currentEnd = session.endDate ?? now
    let proposed = currentEnd.addingTimeInterval(TimeInterval(deltaMinutes * 60))
    let minEnd = session.startDate.addingTimeInterval(60)
    updated.endDate = min(now, max(minEnd, proposed))
    onSaveSession(updated)
  }
}

/// Static celestial medallion kept as a lightweight child view with zero
/// continuous animations to avoid unnecessary CPU/GPU wakeups.
private struct MoonMedallion: View {
  let ringColor: Color
  let size: CGFloat

  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let isDark = colorScheme == .dark
    ZStack {
      Circle()
        .fill(
          RadialGradient(
            colors: [ringColor.opacity(isDark ? 0.30 : 0.18), .clear],
            center: .center,
            startRadius: size * 0.25,
            endRadius: size * 0.92
          )
        )
        .frame(width: size * 1.85, height: size * 1.85)

      Circle()
        .stroke(ringColor.opacity(isDark ? 0.22 : 0.18), lineWidth: 1)
        .frame(width: size + 16, height: size + 16)

      Image("LunaMoonBadge")
        .resizable()
        .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
          Circle()
            .stroke(ringColor.opacity(isDark ? 0.52 : 0.38), lineWidth: 1.5)
        )
        .shadow(color: ringColor.opacity(isDark ? 0.28 : 0.16), radius: 10, x: 0, y: 4)
    }
    .frame(width: size + 24, height: size + 24)
  }
}
