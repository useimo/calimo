# Calimo user guide

[Mac](#mac) · [iPhone and iPad](#iphone-and-ipad) · [Free time](#find-free-time-on-mac) · [Quick entry](#search-and-quick-entry-on-mac) · [Widgets](#widgets) · [Shortcuts](#mac-shortcuts) · [Build](#build-from-source)

## Get started

You can browse dates and traditional holidays without granting calendar access. The interface supports English and Vietnamese.

### Mac

1. Click the date in the menu bar. Hover over a day to preview its agenda or click to select it. Press **Space** to return to today.
2. Open **Settings → Agenda**. Grant access to Calendars and Reminders separately, choose the calendars and lists to show, and set your default calendar and event duration.
3. Under **Settings → Look**, turn on **Lunar dates** and **Traditional holidays**. Choose which weekday columns to shade.
4. Double-click a day to create an event. Press **V** to switch to the [weekly timeline](images/week.png), or **⌘K** to [search or add an item](#search-and-quick-entry-on-mac).

### iPhone and iPad

1. Tap **Allow calendar access** and choose **Allow Full Access** to see and edit events. If you previously declined, tap **Open Settings**.
2. Select a day and tap the **+** in the center of the [bottom bar](images/iphone.png). Tap an existing event to view or edit it. **Calendar options** opens Apple’s controls for invitations and recurring events.
3. Tap the magnifying glass to search titles, locations, notes and links within a year on either side of the selected date. Tap **Today** to return to the current date.
4. Tap the gear at the bottom right to change the theme, first weekday, weekend shading and event dots. Under **New events**, choose a default calendar and duration.

### Sync events with iCloud

[Enable iCloud Calendar](https://support.apple.com/guide/icloud/mme4d73a8727/icloud) with the same Apple Account on each device. Choose the same writable iCloud calendar under **Settings → Agenda** on Mac and **Settings → New events** on iPhone or iPad.

Calimo saves changes through EventKit. The calendar account handles syncing. Events saved to a local calendar stay on that device. Each device remembers its own default calendar.

## Find free time on Mac

Press **⌘K**, enter `45 minutes tomorrow` or `45 phút ngày mai`, then press **Return**. To start from the selected date instead, press **⌘K** and click **Find free time**.

<p align="center">
  <img src="images/finder.png" width="47%" alt="Three 45-minute openings with a 10-minute buffer and times in Tokyo">
</p>

1. Search one day or seven. Set working hours, a buffer around busy events and whether to skip weekends.
2. To compare cities, add up to three world clocks in **Settings → General**. Select cities under **Time zones** to apply the same working hours in each city’s local time.
3. Choose from up to three non-overlapping times that start on quarter hours. Use **Copy times** to copy dates, times and time zones without event details. Clicking a time opens a draft. Add a title and click **Save**, or cancel to return to the suggestions.

Calimo checks busy events on your visible calendars, including overnight and all-day events. Events marked free, declined invitations, reminders and local lunar observances leave time available. Other people’s commitments count only if you can see their calendars.

## Search and quick entry on Mac

Use **⌘K** to search titles, notes, locations and links from 95 days before the selected date through 129 days after it. Click a result to see its details. To jump to a date or create a draft, type a query and press **Return**.

| Try typing | What opens |
| --- | --- |
| `2027-02-06` | The first day of Tết in 2027 |
| `Lunch tomorrow 12:30 for 45m` | A 45-minute lunch tomorrow |
| `Review Friday 3pm` | A review on Friday at 3 PM |
| `Guitar Friday 4pm every 2 weeks for 5 times` | Five lessons, two weeks apart |
| `Remind me to buy tea 2027-02-04` | A reminder due on February 4 |
| `Nhắc gọi mẹ sau 2 giờ nữa` | A reminder due in two hours |
| `Nhắc gọi mẹ ngày mai lúc 9h` | A reminder due tomorrow at 9 AM |

Review the date, time and calendar before saving. Events support notes, URLs, all-day scheduling, up to three alerts and repeats with an end date or occurrence count. When editing a series, choose one occurrence or this and future occurrences.

### Agenda actions, meeting links and reminders

Right-click an agenda item, search result or week block to copy a summary or meeting link, open Calendar or manage the item. A copied summary omits notes and guests. Invitation details show pending and tentative replies.

The video button activates 15 minutes before a recognized meeting. Calimo reads the URL, location and notes. For supported meetings inside Microsoft Safe Links, it opens the original protected link. Joining hides the panel even when pinned. A meeting countdown appears in the menu bar during the last hour unless a timer is running.

Timed reminders turn red when due. Date-only reminders become overdue the next day. For repeating reminders, you can complete the current occurrence and undo within eight seconds. Quitting commits a pending completion. Ordinary completions and new single items support one level of undo and redo. Deletion requires confirmation.

## Read the calendar

- **Today** has a soft amber tile. [Select another date](images/selection.png) to give it the theme’s accent color. Today keeps a faint amber background.
- **Weekday holidays** appear in red. If today is a weekday holiday, the red numbers sit on amber. Mac also recognizes all-day events from visible holiday feeds with common English or Vietnamese calendar names.
- **Smaller numbers** show lunar dates calculated for Vietnam time (UTC+7). An asterisk marks a leap month. The moon in the header follows the selected lunar day.
- **Dots** show calendar colors. Calimo gives priority to distinct writable calendars and lists, with up to three dots per day.

To track a birthday or family observance, choose **Settings → Look → Add lunar anniversary** on Mac. Choose whether to include leap months and whether to receive a 9 AM local alert. Months without the chosen day are skipped. Anniversaries stay on that Mac.

### Appearance

Choose **System**, **Light** or **Dark** in **Settings → Look** on Mac or **Settings** on iPhone and iPad. In the [Mac appearance tabs](images/themes.png), select **Dark** to preview **Black Glass**, **Smoke Gray**, **Midnight** and **Indigo**. System follows your device’s appearance, using Light or your chosen dark theme.

Transparency starts at 60%. Reduce Transparency and Increase Contrast make the backgrounds solid. Each full-color widget can have its own theme under **Edit Widget → Theme**.

## Widgets

<p align="center">
  <img src="images/ios-small.png" width="26%" alt="Small iPhone widget with three upcoming dates and event dots">
  &nbsp;
  <img src="images/ios-medium.png" width="55%" alt="Medium iPhone widget with the current week and three events">
</p>

| Widget | What it shows |
| --- | --- |
| Mac, [small or medium](images/mac-widget-light.png) | Today’s Gregorian and lunar dates. Medium adds a [month grid](images/mac-widget-dark.png). Mac widgets have no access to personal calendar data. |
| iPhone or iPad, small | The next three dates with event dots and today’s next event |
| Medium | The current week and up to three events |
| [Large](images/ios-large.png) | A month with both calendars and up to two events |
| Lock Screen | One event |

Preview layouts in **Settings → Widgets** on iPhone or iPad. Search for **Calimo** in the widget gallery. Tap a date to open that day in the app. Widgets prioritize ongoing and upcoming appointments. Calimo schedules refreshes at event boundaries and local midnight. The system controls when they appear.

## Mac shortcuts

| Action | Keys |
| --- | --- |
| Today or go to a date | **Space** or **⇧⌘T** |
| Move by month or year | **← / →** or **↑ / ↓** |
| Move by day or week | **⇧← / ⇧→** or **⇧↑ / ⇧↓** |
| Search, quick entry or free time | **⌘K** |
| New event or reminder | **⌘N** or **⇧⌘N** |
| Join the first available meeting | **⌘J** |
| Show the date in your calendar app | **⌘O** |
| Pin the panel, toggle week numbers or switch views | **P**, **W** or **V** |
| Refresh, open Settings or go back | **⌥⌘R**, **⌘,** or **Esc** |

Type a count before an arrow or **H**, **J**, **K**, **L** to repeat a move. Click the month or year heading to open the [month list](images/months.png) or [year grid](images/years.png). Drag below the grid to show six to ten weeks.

### Menu bar, timers, automation and updates

In **Settings → General**, choose **Weekday**, **Month** and a **Day number** style. Enter `HH:mm` in **Clock format** to add the time. Set a global shortcut here, or see **Settings → Keyboard shortcuts** for the complete list.

Right-click the menu bar date for the timer and settings. **Timer** counts down once. **Focus** alternates work and break sessions. Both support pause and resume. For a custom hourly chime, save an MP3 at `~/Library/Application Support/com.useimo.Calimo/beep.mp3`.

Use `calimo://date/now` or `calimo://date/2027-02-06` in Shortcuts. Opening a day in Apple Calendar requires Automation permission. Calimo also supports date links for [BusyCal](https://www.busymac.com/docs/busycal/70621-url-handler/) and [Fantastical](https://flexibits.com/support/kb/51) when either is the default calendar app.

The Mac panel loads on first open. After the calendar has been hidden for 12 seconds, Calimo releases the view and agenda data. Unsaved editors stay open. With meeting countdowns enabled, Calimo still checks the next two calendar days for meetings.

**Settings → General → Check for updates** looks for a public stable GitHub release. Daily checks are off by default. The request contains no agenda data. You decide whether to download the release.

## Build from source

Calimo requires macOS 27+, iOS 26+ or iPadOS 26+. Open `Calimo.xcodeproj` in Xcode with Swift 6 and the SDK for your target platform. The project uses Apple frameworks and has no third-party runtime dependencies.

| Target | Xcode scheme | Embedded widget |
| --- | --- | --- |
| Mac | `Calimo` | `CalimoWidgets` |
| iPhone and iPad | `CalimoIOS` | `CalimoIOSWidgets` |

### macOS

Build a locally signed Release copy and open it from the repository root. Quit any other Release copy first.

```sh
xcodebuild -project Calimo.xcodeproj -scheme Calimo -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Calimo.app
```

The [DMG](https://github.com/useimo/calimo/releases/latest) contains Calimo and a shortcut to Applications. This build uses ad hoc signing. macOS may block a downloaded copy because it is [unnotarized](https://developer.apple.com/macos/distribution/). You can build directly from source using the command above.

On first launch, Release imports supported preferences from earlier builds. Set your global shortcut again under **Settings → General**. Debug uses a separate bundle identifier and `calimo-preview://` links.

### iOS

The [IPA](https://github.com/useimo/calimo/releases/latest) contains an unsigned device build and the widget. Both need signing with [provisioning profiles](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles) for your device. The simplest way to install a development build is to use Xcode.

Select **CalimoIOS**, choose an iPhone or iPad simulator and press **⌘R**. For a physical device, use the same development team for the app and widget. Put personal signing settings in an ignored `Local.xcconfig` using [the example](../Local.xcconfig.example). Select the paired device in Xcode and run the scheme.

### Tests and packaging

| Command | Purpose |
| --- | --- |
| `swift test` | Run the shared calendar and planning tests. |
| `Scripts/check.sh` | Test the Mac planner and panel, build Debug and Release, verify the widget and render English and Vietnamese previews. |
| `Scripts/check-ios.sh` | Verify the iOS app and embedded widget in Debug and Release on the simulator. |
| `Scripts/package.sh` | Run the Mac checks, verify the local app ZIP and rebuild the extracted source ZIP without personal signing settings. |
| `Scripts/release.sh` | Build and verify the Mac DMG, an unsigned iOS IPA and a checksum file. |

Run Mac checks from a logged-in desktop session. After `Scripts/check.sh`, open the sample calendar with `build/Build/Products/Debug/Calimo.app/Contents/MacOS/Calimo --demo`. It uses fictional data. Previews are in `build/previews/`.

See the [release checklist](Verification.md) for device testing and [Developer ID distribution](Verification.md#developer-id-distribution) for notarization.

[Back to Calimo](../README.md)
