import LunaCore
import SwiftUI

struct DaysView: View {
  let baby: BabyProfileData
  let sessions: [SleepSessionData]
  let prediction: SleepWindowPrediction?
  let onSaveSession: (SleepSessionData) -> Void
  let onDeleteSession: (UUID) -> Void
  var previewNow: Date? = nil

  @State private var rangeDays: Int = 7
  @State private var selectedDate: Date = Calendar.current.startOfDay(for: .now)
  @State private var editingSession: SleepSessionData?
  @State private var showNewEntrySheet = false

  private let calendar = Calendar.current

  var body: some View {
    let referenceNow = previewNow ?? .now
    let days = DayTimelineBuilder.buildDays(
      sessions: sessions,
      days: rangeDays,
      endingAt: referenceNow,
      prediction: prediction,
      calendar: calendar
    )
    let targetDay = previewNow.map { calendar.startOfDay(for: $0) } ?? selectedDate
    let selectedDay = days.first(where: { calendar.isDate($0.date, inSameDayAs: targetDay) }) ?? days.last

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
          height: 310,
          previewNow: previewNow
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
          .font(LunaType.sectionHeader)
          .foregroundStyle(LunaColors.inkSecondary)
        Spacer()
        Text("\(day.sessions.count) \(day.sessions.count == 1 ? "entry" : "entries")")
          .font(LunaType.rowSub.weight(.medium))
          .foregroundStyle(LunaColors.inkTertiary)
          .monospacedDigit()
      }
      .padding(.horizontal, 4)

      VStack(spacing: 0) {
        if day.sessions.isEmpty {
          Text("No sleep recorded for this day.")
            .font(LunaType.rowTime)
            .foregroundStyle(LunaColors.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        } else {
          let rows = numberedRows(for: day.sessions)
          ForEach(Array(rows.enumerated()), id: \.element.session.id) { idx, row in
            let session = row.session
            Button {
              editingSession = session
            } label: {
              HStack(spacing: 10) {
                Circle()
                  .fill(session.isActive ? LunaColors.warm : (session.kind == .night ? LunaColors.night : LunaColors.nap))
                  .frame(width: 8, height: 8)

                Text(row.title)
                  .font(LunaType.rowTitle)
                  .foregroundStyle(LunaColors.ink)

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                  if let end = session.endDate {
                    Text("\(SleepFormatting.compactTime(session.startDate)) – \(SleepFormatting.compactTime(end))")
                      .font(LunaType.rowTime)
                      .foregroundStyle(LunaColors.ink)
                    Text(SleepFormatting.duration(interval: end.timeIntervalSince(session.startDate)))
                      .font(LunaType.rowSub)
                      .foregroundStyle(LunaColors.inkSecondary)
                  } else {
                    Text("\(SleepFormatting.compactTime(session.startDate)) – Now")
                      .font(LunaType.rowTime)
                      .foregroundStyle(LunaColors.warm)
                    Text(SleepFormatting.duration(interval: session.duration(asOf: .now)))
                      .font(LunaType.rowSub)
                      .foregroundStyle(LunaColors.warm.opacity(0.85))
                  }
                }
                .monospacedDigit()

                Image(systemName: "chevron.right")
                  .font(.caption2.weight(.semibold))
                  .foregroundStyle(LunaColors.inkTertiary.opacity(0.6))
              }
              .padding(.horizontal, 14)
              .padding(.vertical, 12)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if idx < rows.count - 1 {
              Divider().padding(.leading, 32)
            }
          }
        }
      }
      .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LunaColors.surface))
    }
  }

  private func numberedRows(for sessions: [SleepSessionData]) -> [(title: String, session: SleepSessionData)] {
    let sorted = sessions.sorted { $0.startDate < $1.startDate }
    var napCounter = 0
    return sorted.map { session in
      if session.kind == .night {
        return ("Night", session)
      }
      napCounter += 1
      return ("Nap \(napCounter)", session)
    }
  }
}
