# Calimo release checks

## Local verification

Run `Scripts/check.sh` in a logged-in macOS 27 desktop session. The script checks Debug and Release, the embedded WidgetKit extension, code signatures, resources and localizations. It runs the app in demo mode and renders both languages under `build/previews/`. The demo calendar is fixed to February 6, 2027. It cannot save to EventKit.

The Swift tests cover Gregorian grids, ISO weeks, date links, Vietnamese lunar dates across time zones, leap months, annual dates, recurrence limits, daylight saving time, overlapping appointments, quick entry, meeting links, timers and the Light and Black Glass defaults, all four dark themes and appearance fallbacks. They also check widget date formatting in English and Vietnamese, event ordering, empty and unauthorized states, and a midnight transition on a 23-hour day.

The planner checks inject an in-memory calendar and a disposable preferences suite. They exercise migration, late refreshes, single-item edits, stale edits, undo and redo, deletion, pending repeat completions, calendar visibility, rapid date changes and the conversion of an EventKit rule into a Foundation rule.

## iOS app and widgets

Run `Scripts/check-ios.sh` to build and verify the app and embedded extension for the iOS simulator in both configurations. Run **CalimoIOS** in Xcode to check the following with a test calendar.

- [ ] Open the app without calendar access. Check that the month and both dates appear. Open `calimo-preview://date/2027-02-06` in Debug and confirm **1/1** and **Tết Nguyên Đán**. Tap **Today**.
- [ ] Grant calendar access from the app. Compare a busy day, an empty day, an overnight event and an all-day event. Verify the app shows the complete day and the widgets prioritize the next appointments.
- [ ] Tap **+** on a selected day, save a test event and check its dot. Find it by title, notes, location and URL. Edit it from search and confirm the change in the agenda. Delete it and check that the dot disappears. Verify that read-only calendars allow viewing and repeated events open on the selected occurrence.
- [ ] Change the appearance, transparency, week start, event dots, weekend shading, default calendar and duration. Relaunch and verify each choice. Compare the calendar, settings, search, widget guide, details and event form. Check the native **More options** sheet and cancel back to the form. Check Reduce Transparency and Increase Contrast.
- [ ] Add all three Home Screen sizes and the rectangular Lock Screen widget. Try English and Vietnamese, light and dark, and a tinted Home Screen. Check event redaction with the device locked.
- [ ] Compare all three full-color Home Screen sizes to the Moonrise previews in Settings. Check a six-week month, a festival and a busy day. Confirm the illustration stays clear of event titles and disappears with Increase Contrast. Check Edit Widget → Theme on both platforms. Choose each theme, then select System and switch between light and dark mode. Verify that the edge follows the system corners and disappears with the system background. Check that the week, lunar dates, event titles and amber date remain legible. Check the red numbers on a weekday holiday when it is today and again after selecting another date.
- [ ] From a fresh install, check that transparency starts at 60%. Check that System switches from Light to Black Glass. Try Smoke Gray, Midnight and Indigo in the open settings sheet. Switch to Light and then back to Dark to verify that the last dark choice is still selected. Check the toolbar and picker colors, then test both ends of the slider and relaunch.
- [ ] Tap each of the three dates in the small widget. Check the dots against the app, including an overnight event and a week spanning two months. Confirm the three dates advance at local midnight.
- [ ] Check the medium week strip above the agenda and the large month grid. Check adjacent weekend columns with a Monday week start and split columns with a Sunday start. Tap a date in each layout to open that day. Tap the agenda to return to today. Check rollover at local midnight and after a time zone change.
- [ ] Revoke calendar access in Settings and reopen Calimo. Confirm that events disappear from the app and the refreshed widgets. Restore access and verify recovery.

## Planning and memory checks

- [ ] On iPhone in English and Vietnamese, verify the plus stays centered with Today on the left and Search and the Settings gear on the right. Verify the controls with and without access and at larger text sizes.
- [ ] On Mac, check the appearance tabs under Look in both languages. Change System, Light and Dark and verify the selected dark palette survives.
- [ ] Enter `45 minutes tomorrow` and `45 phút ngày mai` with ⌘K. Change the hours, buffer, cities, weekend setting and date. Check an all-day event marked busy, one marked free, an overnight meeting and a daylight-saving transition. Revoke access and confirm no suggestions remain.
- [ ] Copy times and check that private titles, locations, participants and notes are absent. Open a slot, cancel back to the finder and then save a disposable event. Confirm the selected start, end and calendar.
- [ ] Verify right-click actions on the agenda, week blocks and search results. Check a wrapped Teams link, joining with ⌘J while pinned, three unique alerts, timed and date-only reminders, and a day with duplicate calendar colors.
- [ ] Measure the Release process with `footprint --noCategories -p PID` before first opening, while open and after 20 seconds hidden. Reopen a hidden calendar and verify it refreshes. Hide a partially edited draft for the same interval and confirm the text survives.
- [ ] Check the default-off update preference. Test a missing public release and a newer stable tag. Follow the GitHub link and verify the app does not install anything.

## Before public distribution

The following checks require live services, device settings or a distribution identity. Use disposable calendars and reminder lists for writes.

- [ ] In General, switch Day number between Text, Outline and Filled. Check that only the number changes in Thu, 24 Dec. Try None, toggle Month and Weekday, then check the clock, meeting and timer suffixes.
- [ ] Test an upgrade with a copy of an earlier preference domain. Confirm calendar selections, appearance, first weekday and clock format. Choose a global shortcut and check for conflicts.
- [ ] On Mac, press the menu bar date and release inside and outside it. Verify there is no pressed background, the date toggles the panel on release inside and right-click or Control-click still opens the menu.
- [ ] Check the Mac transparency slider with all five themes and verify that only the background changes. Enable accessibility overrides and verify that the panel stays opaque.
- [ ] With a disposable iCloud calendar selected on both devices, add an event on Mac, edit it on iPhone, then delete it on Mac. Verify each change on the other device. Hide the preferred calendar and verify Calimo requires another choice before saving.
- [ ] Request Calendars and Reminders separately. Verify denial, revocation while the app is open and recovery. Confirm that hiding a calendar removes it from search and the agenda.
- [ ] Add, edit and delete an appointment with a test account. Test an all-day trip spanning a time change. For a recurring event, compare changes to one occurrence with changes to all following occurrences.
- [ ] Use a second device to modify an open item. Confirm that Calimo rejects the stale edit. Verify the remaining count and next due date of a repeating reminder after the undo interval.
- [ ] Check launch at login, sleep and wake, custom chimes, notification delivery, the global shortcut in another app and date handoff to the default calendar app.
- [ ] Move the menu bar between screens. Try a short display, full-screen Spaces, VoiceOver, larger text, Reduce Transparency and Increase Contrast.
- [ ] Add both widget sizes from the widget gallery. Confirm the next-day change and open a date in the medium widget.
- [ ] Sign the app and extension for distribution, notarize the archive and verify it on another Mac.

## Local package

`Scripts/package.sh` runs the checks and builds `build/Calimo-1.0.0.zip`. It extracts a fresh copy and verifies the signatures and license. It also builds `build/Calimo-1.0.0-Source.zip` from an explicit list of project files, then builds and verifies the extracted project without local signing overrides. A local ad hoc signature is suitable for development on the build Mac. The script does not install or publish the app.

## Release files

Run `Scripts/release.sh` on an Apple silicon Mac. It runs the app and widget checks for both platforms and mounts the DMG read-only to verify the Mac app, widget and Applications shortcut. It strips debug symbols from the unsigned iOS app and widget before packaging and compares both executables with the extracted IPA. The script checks both builds for local paths, provisioning profiles and signing keys.

The DMG, IPA and `SHA256SUMS.txt` are in `build/releases/1.0.0/`. Run `shasum -a 256 -c SHA256SUMS.txt` from that directory to check downloads. Publish only these three files with the matching Git tag. Keep personal development builds and their device identifiers local.

The release uses ad hoc signing for the Mac app. The iOS app and widget need signing before installation. Include those details in release notes. For a notarized Mac app, use the separate workflow below.

## Developer ID distribution

`Scripts/notarize.sh` is a separate, explicit submission to Apple. It requires a valid Developer ID Application identity and a previously configured [notarytool keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Set `DEVELOPER_ID_APPLICATION` to the full identity name and `NOTARY_PROFILE` to the profile name in your shell. Keep signing credentials outside the repository.

The script runs the Mac checks, signs the widget and app with hardened runtime and timestamps, submits a temporary ZIP, staples the ticket and verifies the extracted result with Gatekeeper. It writes `build/Calimo-1.0.0-Notarized.zip`. Keep matching Release dSYMs for crash reports. Publication is a separate step. For update discovery, use a public stable GitHub release tagged with a numeric version such as `v1.0.0`.
