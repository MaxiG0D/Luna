import LunaCore
import SwiftUI

struct WakeWindowBar: View {
  let prediction: SleepWindowPrediction
  let now: Date

  var body: some View {
    VStack(spacing: 6) {
      GeometryReader { geo in
        let width = max(1, geo.size.width)
        let bracket = prediction.bracketRange
        let startX = width * bracket.lowerBound
        let sweetWidth = max(14, width * (bracket.upperBound - bracket.lowerBound))
        let nowProgress = min(1.0, max(0.0, prediction.progress(asOf: now)))
        let dotX = width * nowProgress

        ZStack(alignment: .leading) {
          Capsule()
            .fill(LunaColors.separator.opacity(0.65))
            .frame(height: 6)

          Capsule()
            .fill(LunaColors.warm.opacity(0.18))
            .overlay(
              Capsule()
                .stroke(LunaColors.warm, lineWidth: 1)
            )
            .frame(width: sweetWidth, height: 8)
            .offset(x: min(width - sweetWidth, startX))

          Circle()
            .fill(nowProgress >= bracket.lowerBound ? LunaColors.warm : LunaColors.ink)
            .overlay(
              Circle()
                .stroke(LunaColors.surface, lineWidth: 2)
            )
            .frame(width: 12, height: 12)
            .offset(x: max(0, min(width - 12, dotX - 6)))
        }
        .frame(height: 12)
      }
      .frame(height: 12)

      HStack {
        if let wake = prediction.lastWakeDate {
          Text("Woke \(SleepFormatting.compactTime(wake))")
        } else {
          Text("Awake")
        }
        Spacer()
        Text("Awake \(SleepFormatting.duration(minutes: prediction.awakeMinutes))")
      }
      .font(LunaType.rowSub)
      .foregroundStyle(LunaColors.inkTertiary)
      .monospacedDigit()
    }
  }
}
