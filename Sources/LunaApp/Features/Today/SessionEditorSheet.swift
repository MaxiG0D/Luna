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
  @State private var selectedTags: Set<WakeTag>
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
    _selectedTags = State(initialValue: Set(existingSession?.wakeTags ?? []))
    _notes = State(initialValue: existingSession?.notes ?? "")
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Picker("Type", selection: $kind) {
            ForEach(SleepKind.allCases) { item in
              Text(item.displayName).tag(item)
            }
          }
          .pickerStyle(.segmented)

          if isOngoing {
            DatePicker("Started", selection: $startDate, in: ...Date.now)
          } else {
            DatePicker("Started", selection: $startDate)
          }

          nudgeRow(includeNow: false) { delta in
            let proposed = startDate.addingTimeInterval(TimeInterval(delta * 60))
            if isOngoing {
              startDate = min(Date.now, proposed)
            } else {
              startDate = proposed
            }
          }

          Toggle("Still sleeping", isOn: $isOngoing)

          if isOngoing {
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
              LabeledContent("Elapsed") {
                Text(SleepFormatting.duration(interval: max(0, ctx.date.timeIntervalSince(startDate))))
                  .monospacedDigit()
                  .foregroundStyle(LunaColors.warm)
              }
            }
          } else {
            DatePicker("Woke up", selection: $endDate, in: startDate...)

            nudgeRow(includeNow: true) { delta in
              let minEnd = startDate.addingTimeInterval(60)
              if delta == 0 {
                endDate = max(minEnd, Date.now)
              } else {
                endDate = max(minEnd, endDate.addingTimeInterval(TimeInterval(delta * 60)))
              }
            }

            LabeledContent("Duration") {
              Text(SleepFormatting.duration(interval: max(0, endDate.timeIntervalSince(startDate))))
                .monospacedDigit()
                .foregroundStyle(LunaColors.inkSecondary)
            }
          }
        }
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

        Section("Tags") {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 8)], spacing: 8) {
            ForEach(WakeTag.allCases) { tag in
              let isOn = selectedTags.contains(tag)
              Button {
                if isOn {
                  selectedTags.remove(tag)
                } else {
                  selectedTags.insert(tag)
                }
              } label: {
                Label(tag.displayName, systemImage: tag.systemImage)
                  .font(.caption.weight(.medium))
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 8)
                  .padding(.horizontal, 6)
                  .background(
                    Capsule()
                      .fill(isOn ? LunaColors.warm.opacity(0.18) : LunaColors.surfaceSubtle)
                  )
                  .overlay(
                    Capsule()
                      .stroke(isOn ? LunaColors.warm : Color.clear, lineWidth: 1)
                  )
                  .foregroundStyle(isOn ? LunaColors.warm : LunaColors.ink)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.vertical, 4)
        }

        Section("Notes") {
          TextField("Optional note (e.g. woke crying, short nap)", text: $notes, axis: .vertical)
            .lineLimit(2...5)
        }

        if let existingSession, let onDelete {
          Section {
            Button(role: .destructive) {
              onDelete(existingSession.id)
              dismiss()
            } label: {
              HStack {
                Spacer()
                Text("Delete Entry")
                Spacer()
              }
            }
          }
        }
      }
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
              wakeTags: WakeTag.allCases.filter { selectedTags.contains($0) },
              notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            onSave(updated)
            dismiss()
          }
          .fontWeight(.semibold)
        }
      }
    }
    #if os(macOS)
    .frame(minWidth: 420, minHeight: 520)
    #endif
  }

  private func nudgeRow(includeNow: Bool, onAdjust: @escaping (Int) -> Void) -> some View {
    HStack(spacing: 6) {
      ForEach([-15, -5, 5, 15], id: \.self) { delta in
        Button(delta > 0 ? "+\(delta)m" : "\(delta)m") {
          onAdjust(delta)
        }
        .font(.caption2.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(LunaColors.inkSecondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(LunaColors.surfaceSubtle))
        .buttonStyle(.plain)
      }
      if includeNow {
        Spacer(minLength: 4)
        Button("Now") {
          onAdjust(0)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(LunaColors.warm)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(LunaColors.warm.opacity(0.14)))
        .buttonStyle(.plain)
      }
    }
    .padding(.vertical, 2)
  }
}
