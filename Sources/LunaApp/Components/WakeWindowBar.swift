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
            .fill(LunaColors.separator.opacity(0.55))
            .frame(height: 6)

          Capsule()
            .fill(
              LinearGradient(
                colors: [LunaColors.nap, LunaColors.moonGold],
                startPoint: .leading,
                endPoint: .trailing
              )
            )
            .frame(width: max(6, dotX), height: 6)

          Capsule()
            .fill(LunaColors.warm.opacity(0.20))
            .overlay(
              Capsule()
                .stroke(LunaColors.warm.opacity(0.85), lineWidth: 1)
            )
            .shadow(color: LunaColors.warm.opacity(0.25), radius: 5, x: 0, y: 0)
            .frame(width: sweetWidth, height: 10)
            .offset(x: min(width - sweetWidth, startX))

          Circle()
            .fill(nowProgress >= bracket.lowerBound ? LunaColors.moonGold : LunaColors.ink)
            .overlay(
              Circle()
                .stroke(LunaColors.surface, lineWidth: 2)
            )
            .shadow(color: (nowProgress >= bracket.lowerBound ? LunaColors.moonGold : .black).opacity(0.32), radius: 4, x: 0, y: 1)
            .frame(width: 14, height: 14)
            .offset(x: max(0, min(width - 14, dotX - 7)))
        }
        .frame(height: 14)
      }
      .frame(height: 14)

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
