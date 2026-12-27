import LunaCore
import LunaStorage
import SQLiteData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
  let baby: BabyProfile
  let sessions: [SleepSessionData]
  let isCloudSyncAvailable: Bool
  @Binding var appearance: AppAppearance

  let onSaveBaby: (BabyProfileData) -> Void
  let onShareBaby: () async throws -> SharedRecord
  let onSyncNow: () async -> Void
  let onImportCSV: (URL) throws -> HuckleberryImportResult
  var onRestartLiveActivity: (() async -> String)? = nil

  @State private var name: String = ""
  @State private var birthDate: Date = .now
  @State private var targetNapCount: Int = 0
  @State private var bedtime: Date = .now
  @State private var capLastNapMinutes: Int = 45
  @State private var sweetSpotOffsetMinutes: Int = 0
  @State private var useCustomWakeWindows: Bool = false
  @State private var customWakeWindows: [Int] = []
  @State private var reminderLeadMinutes: Int = 15

  @State private var sharedRecord: SharedRecord?
  @State private var isPreparingShare = false
  @State private var shareError: String?

  @State private var isImportingCSV = false
  @State private var importSummary: String?
  @State private var importError: String?
  @State private var exportURL: URL?

  @State private var notificationStatusMessage: String?

  #if os(iOS) && canImport(ActivityKit)
  @AppStorage(SleepLiveActivityAttributes.showAwakeLiveActivityDefaultsKey, store: LunaEnvironment.sharedDefaults)
  private var showAwakeLiveActivity: Bool = true
  @State private var liveActivityStatus: String = "Checking…"
  #endif

  var body: some View {
    Form {
      Section("Baby") {
        TextField("Name", text: $name)
        DatePicker("Birth date", selection: $birthDate, in: ...Date.now, displayedComponents: .date)
        Picker("Naps per day", selection: $targetNapCount) {
          Text("Auto by age").tag(0)
          Text("4 naps").tag(4)
          Text("3 naps").tag(3)
          Text("2 naps").tag(2)
          Text("1 nap").tag(1)
        }
        DatePicker("Target bedtime", selection: $bedtime, displayedComponents: .hourAndMinute)
        Picker("Last nap cap", selection: $capLastNapMinutes) {
          Text("Off").tag(0)
          Text("30 min").tag(30)
          Text("45 min").tag(45)
          Text("60 min").tag(60)
        }
      }

      Section("DreamWindow") {
        Stepper(value: $sweetSpotOffsetMinutes, in: -30...30, step: 5) {
          LabeledContent("Window adjustment") {
            Text(sweetSpotOffsetMinutes == 0 ? "Auto" : (sweetSpotOffsetMinutes > 0 ? "+\(sweetSpotOffsetMinutes)m" : "\(sweetSpotOffsetMinutes)m"))
              .monospacedDigit()
              .foregroundStyle(sweetSpotOffsetMinutes == 0 ? LunaColors.inkSecondary : LunaColors.warm)
          }
        }

        Toggle("Custom wake windows", isOn: $useCustomWakeWindows)

        if useCustomWakeWindows {
          ForEach(customWakeWindows.indices, id: \.self) { index in
            let isLast = index == customWakeWindows.count - 1
            Stepper(
              value: Binding(
                get: { customWakeWindows[index] },
                set: { customWakeWindows[index] = $0 }
              ),
              in: 30...480,
              step: 5
            ) {
              LabeledContent(isLast ? "Before bedtime" : "Wake window \(index + 1)") {
                Text(SleepFormatting.duration(minutes: customWakeWindows[index]))
                  .monospacedDigit()
                  .foregroundStyle(LunaColors.inkSecondary)
              }
            }
          }
        }

        Picker("Reminder notification", selection: $reminderLeadMinutes) {
          Text("Off").tag(0)
          Text("10 min before").tag(10)
          Text("15 min before").tag(15)
          Text("20 min before").tag(20)
        }

        #if os(iOS) && canImport(ActivityKit)
        Toggle("Live Activity for next sleep", isOn: $showAwakeLiveActivity)

        LabeledContent("Live Activity") {
          Text(liveActivityStatus)
            .font(.caption)
            .foregroundStyle(LunaColors.inkSecondary)
            .multilineTextAlignment(.trailing)
        }
        .task {
          liveActivityStatus = await LiveActivityManager.currentStatus()
        }
        .onChange(of: showAwakeLiveActivity) { _, _ in
          Task {
            try? await Task.sleep(for: .milliseconds(250))
            liveActivityStatus = await LiveActivityManager.currentStatus()
          }
        }

        if let onRestartLiveActivity {
          Button("Restart Live Activity") {
            Task {
              liveActivityStatus = "Restarting…"
              liveActivityStatus = await onRestartLiveActivity()
            }
          }
        }
        #endif

        Button("Enable Notifications") {
          Task {
            let granted = await SleepWindowNotificationScheduler.requestAuthorization()
            notificationStatusMessage = granted ? "DreamWindow reminders enabled." : "Enable notifications in System Settings."
          }
        }

        if let notificationStatusMessage {
          Text(notificationStatusMessage)
            .font(.caption)
            .foregroundStyle(LunaColors.inkSecondary)
        }
      }

      Section("iCloud Partner Sharing") {
        HStack {
          Label("Status", systemImage: "icloud")
          Spacer()
          Text(isCloudSyncAvailable ? "Connected" : "Local only")
            .foregroundStyle(isCloudSyncAvailable ? LunaColors.inkSecondary : LunaColors.warm)
        }

        Button {
          isPreparingShare = true
          shareError = nil
          Task {
            do {
              let record = try await onShareBaby()
              await MainActor.run {
                sharedRecord = record
                isPreparingShare = false
              }
            } catch {
              await MainActor.run {
                shareError = error.localizedDescription
                isPreparingShare = false
              }
            }
          }
        } label: {
          HStack {
            Label("Share with Partner", systemImage: "person.2")
            Spacer()
            if isPreparingShare {
              ProgressView()
                .controlSize(.small)
            }
          }
        }
        .disabled(isPreparingShare || !isCloudSyncAvailable)

        if isCloudSyncAvailable {
          Button("Sync Now") {
            Task { await onSyncNow() }
          }
        }

        if let shareError {
          Text(shareError)
            .font(.caption)
            .foregroundStyle(LunaColors.wake)
        }
      }

      Section("Huckleberry Import & Backup") {
        Button {
          isImportingCSV = true
          importError = nil
        } label: {
          Label("Import Huckleberry CSV", systemImage: "square.and.arrow.down")
        }

        Button {
          prepareExport()
        } label: {
          Label("Export Sleep History CSV", systemImage: "square.and.arrow.up")
        }

        if let exportURL {
          ShareLink(item: exportURL) {
            Text("Share Exported CSV (\(exportURL.lastPathComponent))")
              .font(.caption)
              .foregroundStyle(LunaColors.warm)
          }
        }

        if let importSummary {
          Text(importSummary)
            .font(.caption)
            .foregroundStyle(LunaColors.inkSecondary)
        }

        if let importError {
          Text(importError)
            .font(.caption)
            .foregroundStyle(LunaColors.wake)
        }
      }

      Section("Appearance") {
        Picker("Theme", selection: $appearance) {
          ForEach(AppAppearance.allCases) { mode in
            Text(mode.displayName).tag(mode)
          }
        }
        .pickerStyle(.segmented)
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .background(LunaColors.canvas.ignoresSafeArea())
    .navigationTitle("Settings")
    .onAppear(perform: loadFromBaby)
    .onChange(of: baby) { _, _ in loadFromBaby() }
    .onChange(of: name) { _, _ in persistChanges() }
    .onChange(of: birthDate) { _, _ in persistChanges() }
    .onChange(of: targetNapCount) { _, _ in
      syncCustomWindowCountIfNeeded()
      persistChanges()
    }
    .onChange(of: bedtime) { _, _ in persistChanges() }
    .onChange(of: capLastNapMinutes) { _, _ in persistChanges() }
    .onChange(of: sweetSpotOffsetMinutes) { _, _ in persistChanges() }
    .onChange(of: useCustomWakeWindows) { _, isOn in
      if isOn {
        syncCustomWindowCountIfNeeded(forceResetIfEmpty: true)
      }
      persistChanges()
    }
    .onChange(of: customWakeWindows) { _, _ in
      if useCustomWakeWindows {
        persistChanges()
      }
    }
    .onChange(of: reminderLeadMinutes) { _, _ in persistChanges() }
    .sheet(item: $sharedRecord) { record in
      LunaCloudShareSheet(sharedRecord: record)
    }
    .fileImporter(
      isPresented: $isImportingCSV,
      allowedContentTypes: [.commaSeparatedText, .plainText],
      allowsMultipleSelection: false
    ) { result in
      switch result {
      case .success(let urls):
        guard let url = urls.first else { return }
        do {
          let res = try onImportCSV(url)
          importSummary = "Imported \(res.newSessions.count) sleep entries (\(res.skippedDuplicates) duplicates skipped)."
          importError = nil
        } catch {
          importError = error.localizedDescription
        }
      case .failure(let error):
        importError = error.localizedDescription
      }
    }
  }

  private func loadFromBaby() {
    name = baby.name
    birthDate = baby.birthDate
    targetNapCount = baby.targetNapCount ?? 0
    let cal = Calendar.current
    let h = baby.bedtimeMinutesFromMidnight / 60
    let m = baby.bedtimeMinutesFromMidnight % 60
    bedtime = cal.date(bySettingHour: h, minute: m, second: 0, of: .now) ?? .now
    capLastNapMinutes = baby.capLastNapMinutes ?? 0
    sweetSpotOffsetMinutes = baby.sweetSpotOffsetMinutes
    reminderLeadMinutes = baby.reminderLeadMinutes
    if let savedCustom = SleepFormatting.decodeIntArray(csv: baby.customWakeWindowCSV) {
      useCustomWakeWindows = true
      customWakeWindows = savedCustom
    } else {
      useCustomWakeWindows = false
      let profile = baby.toCore()
      let resolved = SleepWindowEngine.resolvedBaseWakeWindows(
        profile: profile,
        ageMonths: profile.ageInMonths(asOf: .now)
      )
      customWakeWindows = resolved.windows
    }
  }

  private func syncCustomWindowCountIfNeeded(forceResetIfEmpty: Bool = false) {
    let profile = BabyProfileData(
      id: baby.id,
      name: name,
      birthDate: birthDate,
      targetNapCount: targetNapCount == 0 ? nil : targetNapCount,
      bedtimeMinutesFromMidnight: SleepFormatting.minutesFromMidnight(bedtime),
      capLastNapMinutes: capLastNapMinutes == 0 ? nil : capLastNapMinutes,
      sweetSpotOffsetMinutes: sweetSpotOffsetMinutes,
      customWakeWindowMinutes: nil,
      reminderLeadMinutes: reminderLeadMinutes
    )
    let resolved = SleepWindowEngine.resolvedBaseWakeWindows(
      profile: profile,
      ageMonths: profile.ageInMonths(asOf: .now)
    )
    if (forceResetIfEmpty && customWakeWindows.isEmpty) || customWakeWindows.count != resolved.windows.count {
      customWakeWindows = resolved.windows
    }
  }

  private func persistChanges() {
    let customValues: [Int]? = useCustomWakeWindows && !customWakeWindows.isEmpty ? customWakeWindows : nil
    let data = BabyProfileData(
      id: baby.id,
      name: name.trimmingCharacters(in: .whitespacesAndNewlines),
      birthDate: birthDate,
      targetNapCount: targetNapCount == 0 ? nil : targetNapCount,
      bedtimeMinutesFromMidnight: SleepFormatting.minutesFromMidnight(bedtime),
      capLastNapMinutes: capLastNapMinutes == 0 ? nil : capLastNapMinutes,
      sweetSpotOffsetMinutes: sweetSpotOffsetMinutes,
      customWakeWindowMinutes: customValues,
      reminderLeadMinutes: reminderLeadMinutes
    )
    if data != baby.toCore() {
      onSaveBaby(data)
    }
  }

  private func prepareExport() {
    let csv = HuckleberryCSVImporter.exportCSV(sessions: sessions)
    let fileURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("Luna-Sleep-\(Date().formatted(.iso8601.year().month().day())).csv")
    do {
      try csv.write(to: fileURL, atomically: true, encoding: .utf8)
      exportURL = fileURL
    } catch {
      importError = error.localizedDescription
    }
  }
}
