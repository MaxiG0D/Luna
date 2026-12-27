#if os(macOS)
import AppKit
import Foundation
import LunaCore
import SwiftUI

@MainActor
enum DemoShowcase {
  static func exportAll(to directory: URL) async {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let calendar = Calendar.current
    let now = calendar.date(bySettingHour: 15, minute: 35, second: 0, of: .now) ?? .now
    let birthDate = calendar.date(byAdding: .month, value: -5, to: calendar.date(byAdding: .day, value: -14, to: now) ?? now) ?? now
    let baby = BabyProfileData(
      name: "Maya",
      birthDate: birthDate,
      targetNapCount: 3,
      bedtimeMinutesFromMidnight: 19 * 60 + 30,
      capLastNapMinutes: 45
    )
    let sessions = makeDemoSessions(babyID: baby.id, now: now, calendar: calendar)
    let prediction = SleepWindowEngine.predict(for: baby, sessions: sessions, now: now, calendar: calendar)

    // Mac Hero Light
    await renderToFile(
      framedWindow(tab: "Today", colorScheme: .light) {
        TodayView(
          baby: baby,
          prediction: prediction,
          sessions: sessions,
          onStartSleep: { _ in },
          onEndSleep: { _ in },
          onSaveSession: { _ in },
          onDeleteSession: { _ in },
          onQuickNudge: { _ in }
        )
      },
      size: NSSize(width: 1060, height: 700),
      colorScheme: .light,
      to: directory.appendingPathComponent("hero-light.png")
    )

    // Mac Days Light
    await renderToFile(
      framedWindow(tab: "Days", colorScheme: .light) {
        DaysView(
          baby: baby,
          sessions: sessions,
          prediction: prediction,
          onSaveSession: { _ in },
          onDeleteSession: { _ in }
        )
      },
      size: NSSize(width: 1280, height: 760),
      colorScheme: .light,
      to: directory.appendingPathComponent("days-light.png")
    )

    // Mac Nights 3 a.m. Dark
    await renderToFile(
      framedWindow(tab: "Nights", colorScheme: .dark) {
        NightInsightsView(sessions: sessions)
      },
      size: NSSize(width: 1280, height: 760),
      colorScheme: .dark,
      to: directory.appendingPathComponent("nights-dark.png")
    )

    // iPhone Triptych (Light Today, Light Days, Dark Night Waking)
    let phoneSize = NSSize(width: 382, height: 760)
    let p1 = await renderImage(
      framedPhone(title: "Today", activeTab: 0, colorScheme: .light) {
        TodayView(
          baby: baby,
          prediction: prediction,
          sessions: sessions,
          onStartSleep: { _ in },
          onEndSleep: { _ in },
          onSaveSession: { _ in },
          onDeleteSession: { _ in },
          onQuickNudge: { _ in },
          forceCompactLayout: true
        )
      },
      size: phoneSize,
      colorScheme: .light
    )
    let p2 = await renderImage(
      framedPhone(title: "Days", activeTab: 1, colorScheme: .light) {
        DaysView(
          baby: baby,
          sessions: sessions,
          prediction: prediction,
          onSaveSession: { _ in },
          onDeleteSession: { _ in }
        )
      },
      size: phoneSize,
      colorScheme: .light
    )
    let p3 = await renderImage(
      framedPhone(title: "Night Waking", activeTab: 2, colorScheme: .dark) {
        NightInsightsView(sessions: sessions)
      },
      size: phoneSize,
      colorScheme: .dark
    )
    if let p1, let p2, let p3 {
      await renderToFile(
        triptychBackdrop(phones: [p1, p2, p3]),
        size: NSSize(width: 1340, height: 860),
        colorScheme: .light,
        to: directory.appendingPathComponent("iphone.png")
      )
    }
  }

  private static func renderToFile<V: View>(_ view: V, size: NSSize, colorScheme: ColorScheme, to url: URL) async {
    guard let image = await renderImage(view, size: size, colorScheme: colorScheme),
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:])
    else { return }
    try? png.write(to: url, options: .atomic)
  }

  private static func renderImage<V: View>(_ view: V, size: NSSize, colorScheme: ColorScheme) async -> NSImage? {
    let window = NSWindow(
      contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    let appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
    window.appearance = appearance
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false

    let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
    hosting.frame = NSRect(origin: .zero, size: size)
    hosting.wantsLayer = true
    window.contentView = hosting

    window.orderBack(nil)
    hosting.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    try? await Task.sleep(for: .milliseconds(450))
    hosting.layoutSubtreeIfNeeded()
    window.displayIfNeeded()

    let pixelW = Int(size.width * 2)
    let pixelH = Int(size.height * 2)
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: pixelW,
      pixelsHigh: pixelH,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      window.orderOut(nil)
      return nil
    }
    rep.size = size
    if let appearance {
      appearance.performAsCurrentDrawingAppearance {
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
      }
    } else {
      hosting.cacheDisplay(in: hosting.bounds, to: rep)
    }
    window.orderOut(nil)

    let image = NSImage(size: size)
    image.addRepresentation(rep)
    return image
  }

  private static func triptychBackdrop(phones: [NSImage]) -> some View {
    ZStack {
      LinearGradient(
        colors: [
          Color(red: 236 / 255, green: 231 / 255, blue: 223 / 255),
          Color(red: 224 / 255, green: 230 / 255, blue: 237 / 255),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )

      HStack(spacing: 45) {
        ForEach(Array(phones.enumerated()), id: \.offset) { _, img in
          Image(nsImage: img)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: 382, height: 760)
            .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
            .shadow(color: Color.black.opacity(0.20), radius: 24, x: 0, y: 14)
        }
      }
      .padding(.horizontal, 52)
      .padding(.vertical, 50)
    }
  }

  private static func framedPhone<Content: View>(
    title: String,
    activeTab: Int,
    colorScheme: ColorScheme,
    @ViewBuilder content: () -> Content
  ) -> some View {
    let isDark = colorScheme == .dark
    let screenBg = isDark ? Color.black : Color(red: 244 / 255, green: 243 / 255, blue: 239 / 255)
    let ink = isDark ? Color(red: 237 / 255, green: 234 / 255, blue: 228 / 255) : Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    let muted = isDark ? Color(red: 152 / 255, green: 150 / 255, blue: 144 / 255) : Color(red: 110 / 255, green: 110 / 255, blue: 115 / 255)
    let warm = isDark ? Color(red: 222 / 255, green: 138 / 255, blue: 94 / 255) : Color(red: 200 / 255, green: 109 / 255, blue: 68 / 255)
    let tabBarBg = isDark ? Color(red: 18 / 255, green: 18 / 255, blue: 20 / 255) : Color.white.opacity(0.92)
    let tabs: [(String, String)] = [
      ("Today", "clock"),
      ("Days", "calendar"),
      ("Nights", "moon.fill"),
      ("Settings", "gearshape"),
    ]

    return ZStack {
      RoundedRectangle(cornerRadius: 44, style: .continuous)
        .fill(Color(red: 26 / 255, green: 26 / 255, blue: 29 / 255))

      VStack(spacing: 0) {
        // Status bar + dynamic island
        ZStack {
          HStack {
            Text("15:35")
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(ink)
              .monospacedDigit()
            Spacer()
            HStack(spacing: 5) {
              Image(systemName: "wifi")
                .font(.system(size: 11, weight: .semibold))
              Image(systemName: "battery.100")
                .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(ink)
          }
          Capsule()
            .fill(Color.black)
            .frame(width: 96, height: 24)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 6)

        // Large nav title
        HStack {
          Text(title)
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(ink)
          Spacer()
          if activeTab < 2 {
            Image(systemName: "plus")
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(warm)
          }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 2)

        content()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipped()

        // Bottom tab bar
        HStack {
          ForEach(Array(tabs.enumerated()), id: \.offset) { idx, item in
            VStack(spacing: 3) {
              Image(systemName: item.1)
                .font(.system(size: 16, weight: idx == activeTab ? .semibold : .regular))
              Text(item.0)
                .font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(idx == activeTab ? warm : muted)
            .frame(maxWidth: .infinity)
          }
        }
        .padding(.top, 9)
        .padding(.bottom, 12)
        .padding(.horizontal, 8)
        .background(tabBarBg)
      }
      .background(screenBg)
      .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
      .padding(8)
    }
    .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
    .environment(\.colorScheme, colorScheme)
  }

  private static func framedWindow<Content: View>(
    tab: String,
    colorScheme: ColorScheme,
    @ViewBuilder content: () -> Content
  ) -> some View {
    let isDark = colorScheme == .dark
    let backdropColors: [Color] = isDark
      ? [Color(red: 14 / 255, green: 17 / 255, blue: 26 / 255), Color(red: 28 / 255, green: 22 / 255, blue: 20 / 255)]
      : [Color(red: 235 / 255, green: 231 / 255, blue: 223 / 255), Color(red: 225 / 255, green: 230 / 255, blue: 236 / 255)]
    let chromeFill = isDark ? Color(red: 18 / 255, green: 18 / 255, blue: 20 / 255) : Color(red: 248 / 255, green: 247 / 255, blue: 244 / 255)
    let pillTrack = isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)
    let pillActive = isDark ? Color.white.opacity(0.16) : Color.white
    let titleColor = isDark ? Color(red: 237 / 255, green: 234 / 255, blue: 228 / 255) : Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    let mutedColor = isDark ? Color(red: 152 / 255, green: 150 / 255, blue: 144 / 255) : Color(red: 110 / 255, green: 110 / 255, blue: 115 / 255)

    return ZStack {
      LinearGradient(colors: backdropColors, startPoint: .topLeading, endPoint: .bottomTrailing)

      VStack(spacing: 0) {
        HStack {
          HStack(spacing: 8) {
            Circle().fill(Color(red: 255 / 255, green: 95 / 255, blue: 87 / 255)).frame(width: 12, height: 12)
            Circle().fill(Color(red: 254 / 255, green: 188 / 255, blue: 46 / 255)).frame(width: 12, height: 12)
            Circle().fill(Color(red: 40 / 255, green: 200 / 255, blue: 64 / 255)).frame(width: 12, height: 12)
          }
          Spacer()
          HStack(spacing: 4) {
            ForEach(["Today", "Days", "Nights", "Settings"], id: \.self) { item in
              Text(item)
                .font(.system(size: 13, weight: item == tab ? .semibold : .medium))
                .foregroundStyle(item == tab ? titleColor : mutedColor)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(item == tab ? pillActive : .clear))
            }
          }
          .padding(3)
          .background(Capsule().fill(pillTrack))
          Spacer()
          HStack(spacing: 8) {
            Circle().fill(.clear).frame(width: 12, height: 12)
            Circle().fill(.clear).frame(width: 12, height: 12)
            Circle().fill(.clear).frame(width: 12, height: 12)
          }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(chromeFill)

        Divider().opacity(isDark ? 0.25 : 0.6)

        content()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(isDark ? Color.black : Color(red: 244 / 255, green: 243 / 255, blue: 239 / 255))
      }
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 1)
      )
      .shadow(color: Color.black.opacity(isDark ? 0.55 : 0.16), radius: 28, x: 0, y: 14)
      .padding(38)
    }
    .environment(\.colorScheme, colorScheme)
  }

  private static func makeDemoSessions(babyID: UUID, now: Date, calendar: Calendar) -> [SleepSessionData] {
    let todayStart = calendar.startOfDay(for: now)
    var out: [SleepSessionData] = []

    func at(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date {
      let day = calendar.date(byAdding: .day, value: dayOffset, to: todayStart) ?? todayStart
      return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    for offset in -13...0 {
      let improving = Double(offset + 13) / 13.0
      let wakeCount = offset >= -2 ? 1 : (offset >= -6 ? 2 : (offset >= -10 ? 3 : 4))

      if wakeCount == 4 {
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 19, 30), endDate: at(offset - 1, 22, 0), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 22, 18), endDate: at(offset, 0, 45), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 1, 10), endDate: at(offset, 3, 25), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 3, 45), endDate: at(offset, 5, 30), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 5, 45), endDate: at(offset, 7, 0), kind: .night))
      } else if wakeCount == 3 {
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 19, 35), endDate: at(offset - 1, 22, 50), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 23, 10), endDate: at(offset, 2, 15), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 2, 35), endDate: at(offset, 4, 55), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 5, 10), endDate: at(offset, 7, 5), kind: .night))
      } else if wakeCount == 2 {
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 19, 30), endDate: at(offset, 0, 15), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 0, 32), endDate: at(offset, 4, 10), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 4, 24), endDate: at(offset, 7, 8), kind: .night))
      } else {
        out.append(.init(babyID: babyID, startDate: at(offset - 1, 19, 25), endDate: at(offset, 1, 20), kind: .night))
        out.append(.init(babyID: babyID, startDate: at(offset, 1, 35), endDate: at(offset, 7, 10), kind: .night))
      }

      let shift = Int(improving * 10)
      out.append(.init(babyID: babyID, startDate: at(offset, 9, 5 + shift % 10), endDate: at(offset, 10, 20 + shift % 15), kind: .nap))
      out.append(.init(babyID: babyID, startDate: at(offset, 12, 35), endDate: at(offset, 13, 50), kind: .nap))
      if offset < 0 {
        out.append(.init(babyID: babyID, startDate: at(offset, 16, 15), endDate: at(offset, 16, 55), kind: .nap))
      }
    }

    return out
  }
}
#endif
