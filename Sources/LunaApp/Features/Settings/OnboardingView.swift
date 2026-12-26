import LunaCore
import SwiftUI
import UniformTypeIdentifiers

struct OnboardingView: View {
  let onCreate: (BabyProfileData, URL?) -> Void

  @State private var name: String = ""
  @State private var birthDate: Date = Calendar.current.date(byAdding: .month, value: -5, to: .now) ?? .now
  @State private var napCountSelection: Int = 3
  @State private var bedtime: Date = {
    let cal = Calendar.current
    return cal.date(bySettingHour: 19, minute: 30, second: 0, of: .now) ?? .now
  }()
  @State private var capLastNapMinutes: Int = 45
  @State private var pendingCSVURL: URL?
  @State private var isImportingCSV = false

  var body: some View {
    NavigationStack {
      ZStack {
        LunaColors.canvas.ignoresSafeArea()

        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
              Image(systemName: "moon.fill")
                .font(.system(size: 30))
                .foregroundStyle(LunaColors.warm)

              Text("Luna")
                .font(.largeTitle.bold())
                .foregroundStyle(LunaColors.ink)

              Text("Calm sleep tracking for two parents, tuned for wake windows and calmer nights.")
                .font(.body)
                .foregroundStyle(LunaColors.inkSecondary)
            }
            .padding(.top, 16)

            VStack(spacing: 0) {
              labeledRow("Baby's name") {
                TextField("Optional", text: $name)
                  .multilineTextAlignment(.trailing)
              }
              Divider().padding(.leading, 16)
              labeledRow("Birth date") {
                DatePicker("", selection: $birthDate, in: ...Date.now, displayedComponents: .date)
                  .labelsHidden()
              }
              Divider().padding(.leading, 16)
              labeledRow("Naps per day") {
                Picker("", selection: $napCountSelection) {
                  Text("Auto").tag(0)
                  Text("4").tag(4)
                  Text("3").tag(3)
                  Text("2").tag(2)
                  Text("1").tag(1)
                }
                .labelsHidden()
              }
              Divider().padding(.leading, 16)
              labeledRow("Target bedtime") {
                DatePicker("", selection: $bedtime, displayedComponents: .hourAndMinute)
                  .labelsHidden()
              }
              Divider().padding(.leading, 16)
              labeledRow("Last nap cap") {
                Picker("", selection: $capLastNapMinutes) {
                  Text("Off").tag(0)
                  Text("30 min").tag(30)
                  Text("45 min").tag(45)
                  Text("60 min").tag(60)
                }
                .labelsHidden()
              }
            }
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LunaColors.surface))

            Button {
              isImportingCSV = true
            } label: {
              HStack {
                Image(systemName: pendingCSVURL == nil ? "square.and.arrow.down" : "checkmark.circle.fill")
                  .foregroundStyle(LunaColors.warm)
                Text(pendingCSVURL == nil ? "Import Huckleberry CSV (Optional)" : "CSV Ready: \(pendingCSVURL!.lastPathComponent)")
                  .font(.subheadline.weight(.medium))
                  .foregroundStyle(LunaColors.ink)
                Spacer()
              }
              .padding(14)
              .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LunaColors.surface))
            }
            .buttonStyle(.plain)

            Button {
              let profile = BabyProfileData(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                birthDate: birthDate,
                targetNapCount: napCountSelection == 0 ? nil : napCountSelection,
                bedtimeMinutesFromMidnight: SleepFormatting.minutesFromMidnight(bedtime),
                capLastNapMinutes: capLastNapMinutes == 0 ? nil : capLastNapMinutes
              )
              onCreate(profile, pendingCSVURL)
            } label: {
              Text("Start Tracking")
                .font(.headline)
                .foregroundStyle(LunaColors.primaryButtonInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(LunaColors.primaryButtonFill))
            }
            .buttonStyle(.plain)
            .padding(.top, 8)

            Text("Joining a partner? Don't create a new profile — just tap the iCloud invite link they send you.")
              .font(.footnote)
              .foregroundStyle(LunaColors.inkSecondary)
              .multilineTextAlignment(.center)
              .frame(maxWidth: .infinity)
          }
          .padding(24)
          .frame(maxWidth: 460)
          .frame(maxWidth: .infinity)
        }
      }
      .fileImporter(
        isPresented: $isImportingCSV,
        allowedContentTypes: [.commaSeparatedText, .plainText],
        allowsMultipleSelection: false
      ) { result in
        if case .success(let urls) = result, let first = urls.first {
          pendingCSVURL = first
        }
      }
    }
  }

  private func labeledRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    HStack {
      Text(title)
        .font(.body)
        .foregroundStyle(LunaColors.ink)
      Spacer()
      content()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}
