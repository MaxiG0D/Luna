import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
  case system
  case light
  case night3AM

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .night3AM: "3 a.m. Night"
    }
  }

  public var preferredColorScheme: ColorScheme? {
    switch self {
    case .system: nil
    case .light: .light
    case .night3AM: .dark
    }
  }
}

public enum LunaColors {
  private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
    #if os(macOS)
    return Color(nsColor: NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      let c = isDark ? dark : light
      return NSColor(red: c.0 / 255.0, green: c.1 / 255.0, blue: c.2 / 255.0, alpha: 1.0)
    })
    #elseif canImport(UIKit)
    return Color(uiColor: UIColor { traits in
      let isDark = traits.userInterfaceStyle == .dark
      let c = isDark ? dark : light
      return UIColor(red: c.0 / 255.0, green: c.1 / 255.0, blue: c.2 / 255.0, alpha: 1.0)
    })
    #else
    return Color(red: dark.0 / 255.0, green: dark.1 / 255.0, blue: dark.2 / 255.0)
    #endif
  }

  /// Calm Linen Light `#F4F3EF` / True OLED 3 a.m. Dark `#000000`
  public static let canvas = adaptive(light: (244, 243, 239), dark: (0, 0, 0))
  /// Sidebar `#ECEBE6` / `#111113`
  public static let sidebar = adaptive(light: (236, 235, 230), dark: (17, 17, 19))
  /// Elevated card surface `#FFFFFF` / `#161618`
  public static let surface = adaptive(light: (255, 255, 255), dark: (22, 22, 24))
  /// Subtle nested fill `#F3F2EE` / `#1E1E21`
  public static let surfaceSubtle = adaptive(light: (243, 242, 238), dark: (30, 30, 33))
  /// Primary ink `#1C1C1E` / warm ivory `#EDEAE4`
  public static let ink = adaptive(light: (28, 28, 30), dark: (237, 234, 228))
  /// Secondary ink `#6E6E73` / `#989690`
  public static let inkSecondary = adaptive(light: (110, 110, 115), dark: (152, 150, 144))
  /// Tertiary ink `#9A9AA0` / `#63615C`
  public static let inkTertiary = adaptive(light: (154, 154, 160), dark: (99, 97, 92))
  /// Hairline separator
  public static let separator = adaptive(light: (220, 219, 215), dark: (42, 42, 45))
  /// Subtle card border hairline
  public static let cardBorder = adaptive(light: (28, 28, 30), dark: (255, 255, 255))

  /// Night sleep slate blue `#4A6593` / `#6382B8`
  public static let night = adaptive(light: (74, 101, 147), dark: (99, 130, 184))
  /// Soft periwinkle glow matching Live Activity night accent
  public static let periwinkle = adaptive(light: (86, 114, 168), dark: (147, 174, 230))
  /// Nap mist teal `#7AAEC0` / `#6EA8BD`
  public static let nap = adaptive(light: (122, 174, 192), dark: (110, 168, 189))
  /// sleep window / active warm terracotta `#C86D44` / `#DE8A5E`
  public static let warm = adaptive(light: (200, 109, 68), dark: (222, 138, 94))
  /// Warm moon gold matching Live Activity palette
  public static let moonGold = adaptive(light: (218, 134, 80), dark: (240, 166, 113))
  /// Deep apricot gradient end matching Live Activity palette
  public static let deepApricot = adaptive(light: (189, 98, 56), dark: (212, 126, 77))
  /// Wake event coral `#D6615A` / `#E06D66`
  public static let wake = adaptive(light: (214, 97, 90), dark: (224, 109, 102))

  /// Primary CTA background: charcoal in light, warm terracotta in 3 a.m. dark
  public static let primaryButtonFill = adaptive(light: (28, 28, 30), dark: (222, 138, 94))
  /// Primary CTA label
  public static let primaryButtonInk = adaptive(light: (255, 255, 255), dark: (18, 11, 7))
  /// Warm gradient CTA label: white in light, dark espresso in dark
  public static let warmCTAInk = adaptive(light: (255, 255, 255), dark: (24, 15, 10))
}

public enum LunaType {
  #if os(macOS)
  public static let sectionHeader = Font.system(size: 13.5, weight: .semibold)
  public static let cardTitle = Font.system(size: 15, weight: .semibold)
  public static let rowTitle = Font.system(size: 14.5, weight: .medium)
  public static let rowTime = Font.system(size: 14.5, weight: .regular)
  public static let rowSub = Font.system(size: 12.5, weight: .regular)
  public static let statLabel = Font.system(size: 12.5, weight: .medium)
  public static let statValue = Font.system(size: 22, weight: .bold)
  public static let axisTick = Font.system(size: 11.5, weight: .regular)
  public static let legend = Font.system(size: 12, weight: .regular)
  public static let dayHeaderWeekday = Font.system(size: 11.5, weight: .medium)
  public static let dayHeaderNumber = Font.system(size: 13.5, weight: .semibold)
  #else
  public static let sectionHeader = Font.subheadline.weight(.semibold)
  public static let cardTitle = Font.subheadline.weight(.semibold)
  public static let rowTitle = Font.subheadline.weight(.medium)
  public static let rowTime = Font.subheadline
  public static let rowSub = Font.caption
  public static let statLabel = Font.caption.weight(.medium)
  public static let statValue = Font.title3.weight(.bold)
  public static let axisTick = Font.caption2
  public static let legend = Font.caption2
  public static let dayHeaderWeekday = Font.system(size: 10, weight: .medium)
  public static let dayHeaderNumber = Font.caption.weight(.semibold)
  #endif
}

public extension View {
  func lunaCard(padding: CGFloat = 16) -> some View {
    modifier(LunaCardModifier(padding: padding))
  }
}

private struct LunaCardModifier: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let padding: CGFloat

  func body(content: Content) -> some View {
    content
      .padding(padding)
      .background(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .fill(LunaColors.surface)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(
            LunaColors.cardBorder.opacity(colorScheme == .dark ? 0.07 : 0.05),
            lineWidth: 1
          )
      )
  }
}
