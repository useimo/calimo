<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/mac-128@2x.png" width="88" alt="">
</p>

# Calimo

Calimo is a free, open-source calendar for Mac, iPhone and iPad. See Gregorian and Vietnamese lunar dates side by side, in English or Vietnamese. Browse dates and holidays without granting calendar access.

[Latest release](https://github.com/useimo/calimo/releases/latest) · [User guide](docs/Guide.md) · [Mac shortcuts](docs/Guide.md#mac-shortcuts) · [Build from source](#build-and-test)

<p align="center">
  <img src="docs/images/glass.png" width="31%" alt="Tết and a sample agenda on Mac in Light">
  &nbsp;
  <img src="docs/images/dark-glass.png" width="31%" alt="The same calendar in Black Glass">
  &nbsp;
  <img src="docs/images/iphone.png" width="28%" alt="The iPhone calendar with an amber Today tile, red holiday and centered Add button">
</p>

## Key features

- **Lunar dates** with traditional holidays, leap months and [anniversary alerts](docs/Guide.md#read-the-calendar) on Mac.
- **Mac menu bar planner** with a [weekly timeline](docs/images/week.png), reminders, meeting links and focus timers.
- **[Find free time](docs/images/finder.png)** across calendars and time zones. Press **⌘K** on Mac and type `45 minutes tomorrow` or `45 phút ngày mai`.
- **Quick entry** for events and reminders in English and Vietnamese on Mac. Tap **+** to add an event on iPhone and iPad.
- **[Widgets](docs/Guide.md#widgets)** and [light and dark themes](docs/Guide.md#appearance). Select the same iCloud calendar on each device to sync events.

## Install

**Mac** · Apple silicon, macOS 27 or later. Open the [DMG](https://github.com/useimo/calimo/releases/latest), drag Calimo to Applications and launch it. Click the menu bar date. The app is ad hoc signed and unnotarized. If macOS blocks it, [build from source](docs/Guide.md#macos).

**iPhone and iPad** · iOS or iPadOS 26 or later. [Run Calimo from Xcode](docs/Guide.md#ios) with your development team. The release IPA is unsigned. Both the app and widget need signing for your device.

## Build and test

Open `Calimo.xcodeproj` in Xcode with Swift 6. Select `Calimo` for Mac or `CalimoIOS` for iPhone and iPad, choose a destination and press **⌘R**.

Run `swift test` for shared logic, `Scripts/check.sh` for Mac or `Scripts/check-ios.sh` for iOS.

[Release checklist](docs/Verification.md) · [MIT License](LICENSE.txt)
