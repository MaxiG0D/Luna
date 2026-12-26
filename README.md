<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Resources/iOS/Assets.xcassets/AppIcon.appiconset/AppIcon-Dark.png">
    <source media="(prefers-color-scheme: light)" srcset="Resources/iOS/Assets.xcassets/AppIcon.appiconset/AppIcon-Light.png">
    <img alt="Luna app icon" src="Resources/iOS/Assets.xcassets/AppIcon.appiconset/AppIcon-Light.png" width="116">
  </picture>
</p>

<h1 align="center">Luna</h1>

<p align="center">
  A calm, native baby sleep tracker for iPhone, iPad, Mac, and Apple Watch.<br>
  Adaptive DreamWindow predictions, night-waking insights, and private iCloud sharing between parents.
</p>

<p align="center">
  <img alt="Luna Today view on macOS showing next DreamWindow countdown, upcoming schedule, and daytime sleep pace" src="docs/images/hero-light.png">
</p>

<p align="center">
  <img alt="Luna on iPhone: Today DreamWindow, Days schedule grid, and Night Waking in 3 a.m. dark mode" src="docs/images/iphone.png">
</p>

## What it does

- **DreamWindow:** Predicts the next nap or bedtime window using age-based baselines, blends in your baby's rolling 10-day wake windows, trims the next window after short catnaps, and dynamically caps the final nap to protect bedtime.
- **Days schedule grid:** A crisp, pixel-aligned 7D / 14D / 30D view of every nap and night stretch with prominent Day, Night, and Total readouts for the selected day.
- **Night Waking insights:** Tracks longest continuous night stretches, wake counts, time-of-night wake clusters, and how daytime sleep & final wake windows relate to calmer vs. rougher nights.
- **Private iCloud sync & sharing:** Syncs across your own devices through your private CloudKit database and shares directly with your partner via `CKShare` — no third-party servers or subscriptions.
- **Huckleberry CSV import & export:** Bring in existing sleep history in seconds and export your data back out anytime.
- **Built for the whole Apple ecosystem:** iPhone (including iPhone Duo split layout), iPad, macOS with a live Menu Bar sleep timer and [Sparkle](https://sparkle-project.org) auto-updates, Apple Watch + complications, Home & Lock Screen widgets, interactive App Intents, and Dynamic Island / Lock Screen Live Activities.
- **Calm Linen Light & 3 a.m. OLED Dark:** Designed for half-asleep middle-of-the-night logging with true black dark mode and warm terracotta accents.

## Schedule & 3 a.m. Dark Mode

![Luna Days schedule grid in light appearance](docs/images/days-light.png)

![Luna Night Waking analytics in 3 a.m. dark appearance](docs/images/nights-dark.png)

## How DreamWindow works

1. **Age-based baselines:** Starts with sensible defaults for your baby's age (for example, `2h / 2h15 / 2h30 / 2h45` wake windows and a `3h – 3h30` daytime sleep goal at 5 months on 3 naps).
2. **Rolling 10-day personalization:** Once at least 3 recent samples exist for a nap slot, Luna blends **60% personal median + 40% baseline**, clamped to `±35m` so outlier days don't skew predictions.
3. **Short-nap compression:** Naps under 45 minutes shorten the following wake window by `5–20m` to prevent overtiredness.
4. **Smart final-nap cap:** Lets the last nap expand up to 2 hours when earlier naps were short, while still clamping down to protect your target bedtime and final wake window.

## Build from source

Requires Xcode 26+, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and an Apple Developer team for CloudKit / iCloud sharing.

```sh
git clone https://github.com/MaxiG0D/Luna.git
cd Luna
xcodegen generate
open Luna.xcodeproj
```

Run the core unit test suite:

```sh
cd Packages/LunaKit
swift test
```

## Mac releases

Mac builds update themselves with [Sparkle](https://sparkle-project.org) (`Luna → Check for Updates…`), checking `appcast.xml` on this repository's latest GitHub release. To build, Developer ID sign, notarize, and publish a release:

```sh
./Scripts/release-mac.sh 1.0.1
```

## Architecture

| Path | Responsibility |
| --- | --- |
| `Packages/LunaKit/Sources/LunaCore` | Models, `SleepWindowEngine`, `NightWakeAnalyzer`, `DayTimelineBuilder`, Huckleberry CSV importer/exporter |
| `Packages/LunaKit/Sources/LunaStorage` | SQLite/GRDB schema, CloudKit sync & sharing via `sqlite-data`, Live Activity attributes |
| `Sources/LunaApp` | Shared SwiftUI app for iOS, iPadOS, and macOS (Today, Days, Nights, Settings, Mac Menu Bar, Sparkle updater) |
| `Sources/LunaWidgets` | Home Screen, Lock Screen, and Dynamic Island / Live Activity widget extension |
| `Sources/LunaIntents` | Interactive `StartSleepIntent` and `EndSleepIntent` |
| `Sources/LunaWatch` & `LunaWatchWidgets` | Apple Watch companion app and Smart Stack complications |

## License

[MIT](LICENSE)
