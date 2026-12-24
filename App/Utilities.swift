import SwiftUI

struct AnniversaryEditor: View {
    @Environment(Planner.self) var p
    @State var value: Anniversary
    @State private var deleting = false
    var body: some View {
        PageHeader(title: "Lunar anniversary")
        Form {
            Section {
                TextField(tr("Title"), text: $value.title)
                Stepper(tr("Lunar day") + "  \(value.day)", value: $value.day, in: 1...30).actionPointer()
                Stepper(tr("Lunar month") + "  \(value.month)", value: $value.month, in: 1...12).actionPointer()
                Toggle(tr("Also include leap months"), isOn: $value.includeLeap).actionPointer()
                Toggle(tr("Notify at 9 AM"), isOn: $value.alert).actionPointer()
            } footer: {
                Text(tr("Saved on this Mac. Months without the chosen day are skipped."))
            }
            if p.settings.anniversaries.contains(where: { $0.id == value.id }) {
                ActionButton("Delete", "trash", role: .destructive) { deleting = true }
                    .confirmationDialog(tr("Delete this item?"), isPresented: $deleting, titleVisibility: .visible) {
                        Button(tr("Delete"), role: .destructive) {
                            p.settings.anniversaries.removeAll { $0.id == value.id }
                            p.back()
                        }
                    }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
        HStack {
            Spacer()
            ActionButton("Cancel", "xmark", shortcut: "Esc") { p.back() }
            ActionButton("Save", "checkmark", shortcut: "↩") {
                var list = p.settings.anniversaries
                if let i = list.firstIndex(where: { $0.id == value.id }) { list[i] = value }
                else { list.append(value) }
                p.settings.anniversaries = list
                p.back()
            }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(value.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

struct SearchPage: View {
    @Environment(Planner.self) var p
    @FocusState private var focus: Bool
    private var query: String { p.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        @Bindable var model = p
        let request = FreeTimeQuery.parse(query, on: p.selection, now: p.now, calendar: p.calendar)
        let exact = p.calendar.parseDate(query)
        PageHeader(title: "Search or add")
        TextField(tr("Lunch tomorrow 12:30 for 45m"), text: $model.searchQuery)
            .textFieldStyle(.roundedBorder).focused($focus)
            .onSubmit {
                if let request { p.findTime(request) }
                else if let exact { p.select(exact); p.navigate(.calendar) }
                else if !query.isEmpty { p.create(text: query) }
            }
        if request != nil || query.isEmpty {
            Button { p.findTime(request) } label: {
                HStack {
                    Label(tr("Find free time"), systemImage: "clock.badge.checkmark")
                    Spacer()
                    Text(request == nil ? tr("Try “45m tomorrow”") : "↩").font(.callout)
                }.padding(9).contentShape(Rectangle())
            }.buttonStyle(.plain).modifier(Card()).panelHelp(tr("Find free time"))
        }
        if let exact {
            ActionButton("Go to date", "calendar", shortcut: "↩") { p.select(exact); p.navigate(.calendar) }
        }
        if !query.isEmpty {
            Button { p.create(text: query) } label: {
                Label(tr("Review new item"), systemImage: "plus.circle.fill").frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.borderless).panelHelp(tr("Review new item") + (request == nil && exact == nil ? "  (↩)" : "")).padding(8)
        }
        Text(tr("Search includes 95 days before and 130 days from the selected date."))
            .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        ScrollView {
            let start = p.calendar.adding(.day, -95, to: p.selection)
            let items = p.agenda.all.filter { query.isEmpty ? $0.start >= p.selection : $0.start >= start && $0.matches(query) }
            LazyVStack(spacing: 6) {
                if items.isEmpty { Text(tr("No matches")).foregroundStyle(.secondary) }
                ForEach(items) { EntryRow(item: $0, includeDate: true) }
            }.padding(10)
        }.modifier(Card())
        .onAppear { focus = true }
    }
}

struct TimerPage: View {
    @Environment(Planner.self) var p
    @State private var focus = false

    var body: some View {
        @Bindable var p = p
        PageHeader(title: "Timer")
        if let timer = p.settings.countdown {
            Spacer()
            let left = timer.remaining(p.now)
            ZStack {
                Circle().stroke(.primary.opacity(0.08), lineWidth: 9)
                Circle().trim(from: 0, to: min(1, Double(left) / Double(timer.seconds)))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 8) {
                    Text(tr(timer.stage.rawValue)).font(.headline).foregroundStyle(.secondary)
                    Text(String(format: "%02d:%02d", left / 60, left % 60))
                        .font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                }
            }.frame(width: 196, height: 196)
            HStack {
                ActionButton("Stop", "stop.fill") { p.settings.countdown = nil }
                ActionButton(timer.pausedAt == nil ? "Pause" : "Resume", timer.pausedAt == nil ? "pause.fill" : "play.fill") {
                    p.settings.countdown?.togglePause(Date())
                }.buttonStyle(.borderedProminent)
            }.padding()
            Spacer()
        } else {
            PillTabs(selection: $focus, options: [
                .init(false, "Timer", "timer", help: "Start a countdown"),
                .init(true, "Focus", "scope", help: "Alternate work and breaks")
            ])
            Form {
                if focus {
                    Stepper(tr("Work") + "  \(p.settings.focusLength) min", value: $p.settings.focusLength, in: 1...180).actionPointer()
                    Stepper(tr("Break") + "  \(p.settings.breakLength) min", value: $p.settings.breakLength, in: 1...60).actionPointer()
                    Text(tr("Work and break sessions repeat until stopped.")).foregroundStyle(.secondary)
                } else {
                    Stepper(tr("Duration") + "  \(p.settings.timerLength) min", value: $p.settings.timerLength, in: 1...60).actionPointer()
                    Slider(value: Binding(get: { Double(p.settings.timerLength) },
                                          set: { p.settings.timerLength = Int($0) }), in: 1...60, step: 1)
                        .labelsHidden().accessibilityLabel(tr("Duration")).actionPointer()
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
                .contentMargins(.top, 8, for: .scrollContent)
            ActionButton("Start", "play.fill", shortcut: "↩") {
                p.now = Date()
                p.settings.countdown = Countdown(minutes: focus ? p.settings.focusLength : p.settings.timerLength,
                                                  focus: focus, rest: p.settings.breakLength, now: p.now)
            }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
    }
}

struct ShortcutGuide: View {
    @Environment(Planner.self) var p
    private let commands = [
        ("Today", "Space"), ("Day", "⇧← → · H L"), ("Week", "⇧↑ ↓ · K J"), ("Month", "← → · ⇧H L"),
        ("Year", "↑ ↓ · ⇧K J"), ("Choose month", "⇧⌘T"), ("New event", "⌘N"), ("New reminder", "⇧⌘N"),
        ("Search or add", "⌘K"), ("Open Calendar", "⌘O"), ("Join meeting", "⌘J"), ("Pin", "P"),
        ("Week numbers", "W"), ("Week view", "V"), ("Calendar rows", "⌃J K"), ("Day offset", "#"),
        ("Location", "."), ("Undo", "⌘Z"), ("Redo", "⇧⌘Z"), ("Refresh", "⌥⌘R"), ("Settings", "⌘,"),
        ("Hide", "Esc"), ("Quit", "⌘Q")
    ]
    var body: some View {
        PageHeader(title: "Keyboard shortcuts")
        ScrollView {
            VStack(spacing: 12) {
                ForEach(commands, id: \.0) { command in
                    HStack {
                        Text(tr(command.0))
                        Spacer()
                        Text(command.1).font(.body.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }.padding().modifier(Card())
        }
    }
}

struct AboutPage: View {
    private let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    var body: some View {
        PageHeader(title: "About Calimo")
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Calimo").font(.title.bold())
                        Text(tr("Version") + " " + ReleaseChecker.installedVersion)
                            .font(.callout).foregroundStyle(.secondary)
                        Text("© 2026 useimo").foregroundStyle(.secondary)
                    }
                }
                Text(tr("Getting started")).font(.headline)
                Text(tr("Choose calendars and reminder lists in Agenda. Double-click a date to add an event. Press ⌘K to search or type a new item."))
                Text(tr("Use Look to turn on lunar dates and holidays. A star marks a leap month."))
                Text(tr("Pin the window to keep it open when switching apps. Press Esc to go back or hide it."))
                if let license {
                    Divider()
                    Text(license).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding().modifier(Card())
        }
    }
}
