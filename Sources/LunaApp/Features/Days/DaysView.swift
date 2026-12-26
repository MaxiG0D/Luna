import LunaCore
import SwiftUI

struct DaysView: View {
  let baby: BabyProfileData
  let sessions: [SleepSessionData]
  let prediction: SweetSpotPrediction?
  let onSaveSession: (SleepSessionData) -> Void
  let onDeleteSession: (UUID) -> Void

  @State private var rangeDays: Int = 7
  @State private var selectedDate: Date = Calendar.current.startOfDay(for: .now)
  @State private var editingSession: SleepSessionData?
  @State private var showNewEntrySheet = false

  private let calendar = Calendar.current

  var body: some View {
    let days = DayTimelineBuilder.buildDays(
      sessions: sessions,
      days: rangeDays,
      endingAt: .now,
      prediction: prediction,
      calendar: calendar
    )
    let selectedDay = days.first(where: { calendar.isDate($0.date, inSameDayAs: selectedDate) }) ?? days.last

    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        Picker("Range", selection: $rangeDays) {
          Text("7D").tag(7)
          Text("14D").tag(14)
          Text("30D").tag(30)
        }
        .pickerStyle(.segmented)

        SleepPatternChart(
          days: days,
          showDayTotals: true,
          selectedDate: selectedDay?.date,
          onSelectDay: { selectedDate = $0 },
          height: 310
        )
        .lunaCard(padding: 16)

        if let selectedDay {
          daySessionsList(selectedDay)
        }
      }
      .padding(16)
      .padding(.bottom, 76)
      .frame(maxWidth: 920)
      .frame(maxWidth: .infinity)
    }
    .background(LunaColors.canvas.ignoresSafeArea())
    .navigationTitle("Days")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          showNewEntrySheet = true
        } label: {
          Image(systemName: "plus")
        }
        .accessibilityLabel("Log sleep")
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
        defaultKind: .nap,
        onSave: onSaveSession
      )
    }
  }

  private func daySessionsList(_ day: DayTimeline) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        Text(day.isToday ? "Today" : day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
          .font(.footnote.weight(.semibold))
          .foregroundStyle(LunaColors.inkSecondary)
        Spacer()
        Text("Day \(SleepFormatting.duration(minutes: day.totalNapMinutes)) · Night \(SleepFormatting.duration(minutes: day.totalNightMinutes))")
          .font(.caption)
          .foregroundStyle(LunaColors.inkTertiary)
          .monospacedDigit()
      }
      .padding(.horizontal, 4)

      VStack(spacing: 0) {
        if day.sessions.isEmpty {
          Text("No sleep recorded for this day.")
            .font(.subheadline)
            .foregroundStyle(LunaColors.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        } else {
          let sorted = day.sessions.sorted { $0.startDate < $1.startDate }
          ForEach(Array(sorted.enumerated()), id: \.element.id) { idx, session in
            Button {
              editingSession = session
            } label: {
              HStack(spacing: 10) {
                Circle()
                  .fill(session.isActive ? LunaColors.warm : (session.kind == .night ? LunaColors.night : LunaColors.nap))
                  .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                  Text(session.kind.displayName)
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
                  if let end = session.endDate {
                    Text("\(SleepFormatting.compactTime(session.startDate)) – \(SleepFormatting.compactTime(end))")
                      .font(.subheadline)
                      .foregroundStyle(LunaColors.ink)
                    Text(SleepFormatting.duration(interval: end.timeIntervalSince(session.startDate)))
                      .font(.caption)
                      .foregroundStyle(LunaColors.inkSecondary)
                  } else {
                    Text("\(SleepFormatting.compactTime(session.startDate)) – Now")
                      .font(.subheadline)
                      .foregroundStyle(LunaColors.warm)
                    Text(SleepFormatting.duration(interval: session.duration(asOf: .now)))
                      .font(.caption)
                      .foregroundStyle(LunaColors.warm.opacity(0.85))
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

            if idx < sorted.count - 1 {
              Divider().padding(.leading, 32)
            }
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LunaColors.surface))
    }
  }
}
