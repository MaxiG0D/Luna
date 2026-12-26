import LunaCore
import LunaStorage
import SwiftUI

struct SessionEditorSheet: View {
  @Environment(\.dismiss) private var dismiss

  let babyID: UUID
  let existingSession: SleepSessionData?
  let defaultKind: SleepKind
  let onSave: (SleepSessionData) -> Void
  let onDelete: ((UUID) -> Void)?

  @State private var kind: SleepKind
  @State private var startDate: Date
  @State private var isOngoing: Bool
  @State private var endDate: Date
  @State private var notes: String

  init(
    babyID: UUID,
    existingSession: SleepSessionData? = nil,
    defaultKind: SleepKind = .nap,
    onSave: @escaping (SleepSessionData) -> Void,
    onDelete: ((UUID) -> Void)? = nil
  ) {
    self.babyID = babyID
    self.existingSession = existingSession
    self.defaultKind = defaultKind
    self.onSave = onSave
    self.onDelete = onDelete

    let start = existingSession?.startDate ?? Date().addingTimeInterval(-3600)
    let end = existingSession?.endDate ?? Date()
    _kind = State(initialValue: existingSession?.kind ?? defaultKind)
    _startDate = State(initialValue: start)
    _isOngoing = State(initialValue: existingSession?.isActive ?? false)
    _endDate = State(initialValue: max(start.addingTimeInterval(60), end))
    _notes = State(initialValue: existingSession?.notes ?? "")
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          heroSummaryCard
          timesCard
          notesCard

          if let existingSession, let onDelete {
            Button(role: .destructive) {
              onDelete(existingSession.id)
              dismiss()
            } label: {
              Label("Delete Entry", systemImage: "trash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(LunaColors.wake)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                  RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LunaColors.wake.opacity(0.10))
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
          }
        }
        .padding(16)
      }
      .background(LunaColors.canvas.ignoresSafeArea())
      .navigationTitle(existingSession == nil ? "Log Sleep" : "Edit Sleep")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") {
            let finalEnd: Date? = isOngoing ? nil : max(startDate.addingTimeInterval(60), endDate)
            let updated = SleepSessionData(
              id: existingSession?.id ?? UUID(),
              babyID: babyID,
              startDate: startDate,
              endDate: finalEnd,
              kind: kind,
              wakeTags: existingSession?.wakeTags ?? [],
              notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            onSave(updated)
            dismiss()
          }
          .fontWeight(.semibold)
        }
      }
    }
    .tint(LunaColors.warm)
    #if os(iOS)
    .presentationDragIndicator(.visible)
    #endif
    #if os(macOS)
    .frame(minWidth: 440, minHeight: 520)
    #endif
  }

  private var heroSummaryCard: some View {
    let statusColor = isOngoing ? LunaColors.warm : (kind == .night ? LunaColors.night : LunaColors.nap)
    let statusLabel = isOngoing ? "Sleeping now" : (kind == .night ? "Night sleep" : "Nap")

    return VStack(spacing: 16) {
      kindSwitcher

      TimelineView(.periodic(from: .now, by: 15)) { ctx in
        let displayedDuration = isOngoing
          ? max(0, ctx.date.timeIntervalSince(startDate))
          : max(0, endDate.timeIntervalSince(startDate))
        let rangeEnd = isOngoing ? "Now" : SleepFormatting.compactTime(endDate)

        VStack(spacing: 4) {
          HStack(spacing: 6) {
            Circle()
              .fill(statusColor)
              .frame(width: 7, height: 7)
            Text(statusLabel)
              .font(.caption.weight(.semibold))
              .foregroundStyle(statusColor)
          }

          Text(SleepFormatting.duration(interval: displayedDuration))
            .font(.system(size: 38, weight: .bold))
            .tracking(-1)
            .foregroundStyle(LunaColors.ink)
            .monospacedDigit()

          Text("\(SleepFormatting.compactTime(startDate)) – \(rangeEnd)")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(LunaColors.inkSecondary)
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 2)
      }
    }
    .lunaCard(padding: 18)
  }

  private var kindSwitcher: some View {
    HStack(spacing: 4) {
      kindPill(item: .nap, icon: "cloud.sun.fill", activeColor: LunaColors.nap)
      kindPill(item: .night, icon: "moon.stars.fill", activeColor: LunaColors.night)
    }
    .padding(4)
    .background(Capsule().fill(LunaColors.surfaceSubtle))
  }

  private func kindPill(item: SleepKind, icon: String, activeColor: Color) -> some View {
    let isSelected = kind == item
    return Button {
      withAnimation(.easeInOut(duration: 0.16)) {
        kind = item
      }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font(.caption.weight(.semibold))
          .foregroundStyle(isSelected ? activeColor : LunaColors.inkSecondary)
        Text(item.displayName)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(isSelected ? LunaColors.ink : LunaColors.inkSecondary)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
      .background(
        Capsule()
          .fill(isSelected ? LunaColors.surface : Color.clear)
      )
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
  }

  private var timesCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      // Started
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "moon.zzz.fill")
            .font(.subheadline)
            .foregroundStyle(LunaColors.inkSecondary)
          Text("Started")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LunaColors.ink)
          Spacer()
          if isOngoing {
            DatePicker("", selection: $startDate, in: ...Date.now)
              .labelsHidden()
          } else {
            DatePicker("", selection: $startDate)
              .labelsHidden()
          }
        }

        nudgeBar(includeNow: false) { delta in
          let proposed = startDate.addingTimeInterval(TimeInterval(delta * 60))
          startDate = isOngoing ? min(Date.now, proposed) : proposed
        }
      }

      Divider()
        .background(LunaColors.separator.opacity(0.6))

      Toggle("Still sleeping", isOn: $isOngoing)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(LunaColors.ink)
        .tint(LunaColors.warm)

      if !isOngoing {
        Divider()
          .background(LunaColors.separator.opacity(0.6))

        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 8) {
            Image(systemName: "sun.max.fill")
              .font(.subheadline)
              .foregroundStyle(LunaColors.warm)
            Text("Woke up")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(LunaColors.ink)
            Spacer()
            DatePicker("", selection: $endDate, in: startDate...)
              .labelsHidden()
          }

          nudgeBar(includeNow: true) { delta in
            let minEnd = startDate.addingTimeInterval(60)
            if delta == 0 {
              endDate = max(minEnd, Date.now)
            } else {
              endDate = max(minEnd, endDate.addingTimeInterval(TimeInterval(delta * 60)))
            }
          }
        }
      }
    }
    .lunaCard(padding: 16)
    .onChange(of: startDate) { oldStart, newStart in
      if !isOngoing && endDate <= newStart {
        let previousDuration = max(60, endDate.timeIntervalSince(oldStart))
        endDate = newStart.addingTimeInterval(previousDuration)
      }
    }
    .onChange(of: isOngoing) { _, nowOngoing in
      if !nowOngoing {
        endDate = max(startDate.addingTimeInterval(60), Date.now)
      } else if startDate > Date.now {
        startDate = Date.now
      }
    }
  }

  private var notesCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Notes")
        .font(.caption.weight(.semibold))
        .foregroundStyle(LunaColors.inkSecondary)
      TextField("Add a note (optional)", text: $notes, axis: .vertical)
        .font(.subheadline)
        .foregroundStyle(LunaColors.ink)
        .lineLimit(2...4)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lunaCard(padding: 16)
  }

  private func nudgeBar(includeNow: Bool, onAdjust: @escaping (Int) -> Void) -> some View {
    HStack(spacing: 6) {
      ForEach([-15, -5, 5, 15], id: \.self) { delta in
        Button {
          onAdjust(delta)
        } label: {
          Text(delta > 0 ? "+\(delta)m" : "\(delta)m")
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(LunaColors.inkSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LunaColors.surfaceSubtle)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }

      if includeNow {
        Button {
          onAdjust(0)
        } label: {
          Text("Now")
            .font(.caption.weight(.semibold))
            .foregroundStyle(LunaColors.warm)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
              RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LunaColors.warm.opacity(0.14))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
  }
}
