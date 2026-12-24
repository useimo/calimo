import ServiceManagement
import SwiftUI

struct SettingsPage: View {
    @Environment(Planner.self) var p
    @State private var tab = 0
    @State private var launch = SMAppService.mainApp.status == .enabled
    @State private var zone = TimeZone.current.identifier

    var body: some View {
        PageHeader(title: "Settings")
        PillTabs(selection: $tab, options: [
            .init(0, "Look", "paintpalette.fill"),
            .init(1, "Agenda", "list.bullet"),
            .init(2, "General", "gearshape")
        ])
        Form {
            switch tab {
            case 0: display
            case 1: agenda
            default: general
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)
        if tab != 2, !p.demo, case .available(let tag) = p.updates.state {
            Link(tr("View release") + " " + tag, destination: ReleaseChecker.page)
        }
        HStack {
            ActionButton("Keyboard shortcuts", "keyboard") { p.navigate(.shortcuts) }.buttonStyle(.borderless)
            Spacer()
            ActionButton("About Calimo", "info.circle") { p.navigate(.about) }.buttonStyle(.borderless)
            ActionButton("Quit", "power", shortcut: "⌘Q") { NSApp.terminate(nil) }
        }.font(.callout)
    }

    @ViewBuilder private var display: some View {
        @Bindable var model = p
        Section {
            PillTabs(selection: $model.settings.theme, options: [
                .init(.system, "System", "circle.lefthalf.filled"),
                .init(.light, "Light", "sun.max.fill"),
                .init(.dark, "Dark", "moon.fill")
            ])
            .accessibilityLabel(tr("Appearance"))
            .frame(maxWidth: .infinity)
            ThemePicker(appearance: $model.settings.theme, darkTheme: $model.settings.darkTheme)
            TransparencyControl(value: Binding(
                get: { p.settings.transparency ?? Appearance.defaultTransparency },
                set: { p.settings.transparency = $0 }
            ))
            Toggle(tr("Larger text"), isOn: $model.settings.largerText).actionPointer()
            Toggle(tr("Week numbers"), isOn: $model.settings.isoWeeks).actionPointer()
            Picker(tr("First day"), selection: $model.settings.firstWeekday) {
                Text(tr("System")).tag(0)
                ForEach(1...7, id: \.self) { day in Text(p.calendar.weekdaySymbols[day - 1]).tag(day) }
            }.actionPointer()
            Stepper(tr("Calendar rows") + "  \(p.settings.weeks)", value: $model.settings.weeks, in: 6...10).actionPointer()
            Text(tr("Highlight weekdays")).font(.callout)
            WeekdayStrip(editable: true)
            Toggle(tr("Event dots"), isOn: $model.settings.showDots).actionPointer()
            if p.settings.showDots { Toggle(tr("Calendar colors"), isOn: $model.settings.coloredDots).actionPointer() }
            Toggle(tr("Preview on hover"), isOn: $model.settings.previews).actionPointer()
        }
        Section(tr("Vietnamese lunar calendar")) {
            Toggle(tr("Lunar dates"), isOn: $model.settings.lunar).actionPointer()
            Toggle(tr("Traditional holidays"), isOn: $model.settings.holidays).actionPointer()
            ForEach(p.settings.anniversaries) { item in
                Button {
                    p.anniversary = item
                    p.prior = .settings
                    p.navigate(.anniversary)
                } label: {
                    Label(item.title + " · \(item.day)/\(item.month)", systemImage: "moon.stars")
                }.panelHelp(tr("Edit") + " · " + item.title)
            }
            ActionButton("Add lunar anniversary", "plus.circle") { p.create(.anniversary) }
        }
    }

    @ViewBuilder private var agenda: some View {
        @Bindable var model = p
        Section {
            Stepper(tr("Agenda days") + "  \(p.settings.days)", value: $model.settings.days, in: 0...31).actionPointer()
            Picker(tr("Event duration"), selection: $model.settings.eventDuration) {
                ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                    Text("\(minutes) " + tr("min")).tag(minutes)
                }
            }.actionPointer()
            Toggle(tr("Show empty days"), isOn: $model.settings.showEmpty).actionPointer()
            Toggle(tr("Show locations"), isOn: $model.settings.locations).actionPointer()
            Toggle(tr("Show overdue"), isOn: $model.settings.overdue).actionPointer()
            Toggle(tr("Show completed"), isOn: $model.settings.completed).actionPointer()
            Toggle(tr("Keep Join active after meetings"), isOn: $model.settings.allowEnded).actionPointer()
        }
        sources(.event, allowed: p.snapshot.allowsEvents)
        if p.snapshot.allowsEvents {
            let choices = p.writableSources(for: .event)
            Section {
                Picker(tr("Default calendar"), selection: $model.settings.defaultCalendarID) {
                    Text(tr("System")).tag(nil as String?)
                    if let id = p.settings.defaultCalendarID, !choices.contains(where: { $0.id == id }) {
                        Text(tr("Unavailable")).tag(id)
                    }
                    ForEach(choices) { Text($0.title).tag($0.id) }
                }.actionPointer()
            } footer: {
                Text(tr("For iCloud sync, enable iCloud Calendar and choose the same iCloud calendar on both devices."))
            }
        }
        sources(.reminder, allowed: p.snapshot.allowsReminders)
        ActionButton("Refresh", "arrow.clockwise", shortcut: "⌥⌘R") { p.refresh() }
    }

    @ViewBuilder private func sources(_ kind: EntryKind, allowed: Bool) -> some View {
        Section(tr(kind == .event ? "Calendars" : "Reminders")) {
            if !allowed {
                ActionButton(kind == .event ? "Allow Calendars" : "Allow Reminders",
                             kind == .event ? "calendar" : "checklist") { p.authorize(kind) }
                ActionButton("Privacy settings", "hand.raised") {
                    let pane = kind == .event ? "Calendars" : "Reminders"
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane) {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                ForEach(p.snapshot.sources.filter { $0.kind == kind }) { source in
                    Toggle(isOn: Binding(get: { p.settings.selected?.contains(source.id) ?? true }, set: { enabled in
                        var selected = p.settings.selected ?? Set(p.snapshot.sources.map(\.id))
                        if enabled { selected.insert(source.id) } else { selected.remove(source.id) }
                        p.settings.selected = selected
                    })) {
                        HStack {
                            Circle().fill(Color(source.color)).frame(width: 9, height: 9)
                            Text(source.title)
                            if !source.writable { Image(systemName: "lock").foregroundStyle(.secondary) }
                        }
                    }.actionPointer()
                }
            }
        }
    }

    @ViewBuilder private var general: some View {
        @Bindable var model = p
        Section(tr("Menu bar")) {
            Picker(tr("Day number"), selection: $model.settings.iconStyle) {
                Text(tr("Text")).tag(MenuDateStyle.text)
                Text(tr("Outline")).tag(MenuDateStyle.outline)
                Text(tr("Filled")).tag(MenuDateStyle.filled)
                Text(tr("None")).tag(MenuDateStyle.none)
            }.actionPointer()
            Toggle(tr("Month"), isOn: $model.settings.showMonth).actionPointer()
            Toggle(tr("Weekday"), isOn: $model.settings.showWeekday).actionPointer()
            Toggle(tr("Meeting countdown"), isOn: $model.settings.nextMeeting).actionPointer()
            TextField(tr("Clock format"), text: $model.settings.clock, prompt: Text("HH:mm"))
            Toggle(tr("Hourly chime"), isOn: $model.settings.chime).actionPointer()
        }
        Section {
            Toggle(tr("Launch at login"), isOn: Binding(get: { launch }, set: { enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                    launch = SMAppService.mainApp.status == .enabled
                    if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
                } catch { p.error = error.localizedDescription }
            })).actionPointer().disabled(p.demo)
            Toggle(tr("Open at top right"), isOn: $model.settings.upperRight).actionPointer()
            ActionButton(p.recording ? "Press shortcut…" : (p.settings.shortcut?.label ?? "Set global shortcut"), "keyboard") {
                p.recording.toggle()
            }
            if p.settings.shortcut != nil {
                ActionButton("Clear shortcut", "delete.left") { p.recording = false; p.settings.shortcut = nil }
            }
        }
        UpdateSettings()
        Section(tr("Time zones")) {
            ForEach(p.settings.zones, id: \.self) { zone in
                HStack {
                    Text(zone)
                    Spacer()
                    IconButton("Remove", "minus.circle") { p.settings.zones.removeAll { $0 == zone } }
                }
            }
            if p.settings.zones.count < 3 {
                Picker(tr("City"), selection: $zone) {
                    ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) }
                }.actionPointer()
                ActionButton("Add time zone", "plus.circle") { p.settings.zones.append(zone) }.disabled(p.settings.zones.contains(zone))
            }
        }
    }
}

private struct UpdateSettings: View {
    @Environment(Planner.self) private var p
    var body: some View {
        @Bindable var checker = p.updates
        Section {
            Toggle(tr("Check for updates daily"), isOn: $checker.automatic).actionPointer()
            ActionButton("Check for updates", "arrow.clockwise") { checker.check() }
                .disabled(checker.state == .checking)
            switch checker.state {
            case .idle: EmptyView()
            case .checking: ProgressView().controlSize(.small)
            case .current: Text(tr("Calimo is up to date."))
            case .available(let tag): Link(tr("View release") + " " + tag, destination: ReleaseChecker.page)
            case .unavailable: Text(tr("No public release is available."))
            case .failed: Text(tr("Could not check for updates. Try again later."))
            }
        } footer: {
            Text(tr("Checks GitHub for stable releases. You choose whether to download an update."))
        }.disabled(p.demo)
    }
}
