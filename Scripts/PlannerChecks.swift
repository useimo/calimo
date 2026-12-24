import Foundation
import EventKit

private actor MemoryCalendar: CalendarBackend {
    private var items: [Entry] = []
    private var calls = 0
    private(set) var writes = 0

    func authorize(_ kind: EntryKind) -> Bool { true }
    func meetings(range: Range<Date>, selected: Set<String>?) -> [Entry] { [] }

    func snapshot(range: Range<Date>, calendar: Calendar, selected: Set<String>?, completed: Bool) async -> CalendarSnapshot {
        calls += 1
        let number = calls
        let source = Source(id: "local", title: "Test list", kind: .reminder, writable: true, color: .iris)
        var result = CalendarSnapshot(sources: [source], items: items.filter { selected?.contains($0.sourceID) ?? true }, allowsEvents: true, allowsReminders: true)
        if number == 1 {
            // Complete the oldest operation last, ignoring cancellation at the transport boundary.
            result.sources = []
            await withCheckedContinuation { continuation in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.35) { continuation.resume() }
            }
        }
        return result
    }

    func save(_ draft: Draft, calendar: Calendar) throws -> Entry? {
        if let original = draft.original, !items.contains(original) { throw StoreIssue.changed }
        let entry = Entry(key: draft.original?.key ?? UUID().uuidString, kind: draft.kind, title: draft.title,
                          start: draft.start, end: draft.end, sourceID: draft.sourceID,
                          recurring: draft.cadence != .none, writable: true)
        items.removeAll { $0.key == entry.key }
        items.append(entry)
        writes += 1
        return entry
    }

    func remove(_ entry: Entry, future: Bool, calendar: Calendar) throws {
        guard items.contains(entry) else { throw StoreIssue.changed }
        items.removeAll { $0.key == entry.key }
        writes += 1
    }

    func complete(_ entry: Entry, calendar: Calendar) throws -> Entry? {
        guard let index = items.firstIndex(of: entry) else { throw StoreIssue.changed }
        items[index].completed.toggle()
        writes += 1
        return items[index]
    }
}

@main @MainActor enum Checks {
    static func settle(_ planner: Planner) async throws {
        for _ in 0..<300 where planner.loading || planner.isSaving {
            try await Task.sleep(for: .milliseconds(10))
        }
        precondition(!planner.loading && !planner.isSaving && planner.error == nil)
    }

    private static func checkWeekdayHolidays(_ demo: Planner) {
        let calendar = demo.calendar
        let tet = calendar.days(from: demo.today, count: 3)
        guard let weekday = tet.first(where: { !calendar.isDateInWeekend($0) }) else {
            preconditionFailure("Expected a workday during the three days of Tết")
        }
        demo.settings.highlightDays = [calendar.component(.weekday, from: weekday)]
        precondition(demo.weekdayHoliday(on: weekday)?.kind == .holiday)
        demo.settings.holidays = false
        precondition(demo.weekdayHoliday(on: weekday) == nil)
        precondition(CalendarSnapshot.hasHolidayName("Holidays in Vietnam"))
        precondition(CalendarSnapshot.hasHolidayName("Ngày lễ ở Việt Nam"))
        precondition(!CalendarSnapshot.hasHolidayName("Holiday plans"))
        demo.snapshot.holidayCalendars = ["holidays"]
        let holiday = Entry(key: "sample", kind: .event, title: "Day off", start: weekday,
                            end: weekday, allDay: true, sourceID: "holidays")
        var appointment = holiday
        appointment.allDay = false
        var ordinary = holiday
        ordinary.sourceID = "work"
        ordinary.title = "Holidays"
        demo.agenda.days[weekday] = [appointment, ordinary]
        precondition(demo.weekdayHoliday(on: weekday) == nil)
        for day in calendar.days(from: demo.today, count: 7) {
            var entry = holiday
            entry.start = day
            entry.end = calendar.adding(.day, 1, to: day)
            demo.agenda.days[day, default: []].append(entry)
            precondition(demo.weekdayHoliday(on: day) == (calendar.isDateInWeekend(day) ? nil : entry))
        }
        print("Weekday holidays respect calendar weekends, traditional holidays and visible holiday feeds")
    }

    static func main() async throws {
        func checkRelease(_ tag: String, installed: String = "1.0.0", prerelease: Bool = false) -> ReleaseChecker.State {
            let payload = #"{"tag_name":"\#(tag)","draft":false,"prerelease":\#(prerelease)}"#
            return ReleaseChecker.result(status: 200, data: Data(payload.utf8), installed: installed)
        }
        precondition(checkRelease("v1.0.0") == .current)
        precondition(checkRelease("v1.0.1") == .available("v1.0.1"))
        precondition(checkRelease("v1.10.0", installed: "1.9.1") == .available("v1.10.0"))
        precondition(checkRelease("v0.9.9") == .current)
        precondition(checkRelease("1.1.0-beta") == .failed)
        precondition(checkRelease("1.1", prerelease: true) == .failed)
        precondition(ReleaseChecker.result(status: 404, data: Data(), installed: "1.0.0") == .unavailable)
        precondition(ReleaseChecker.result(status: 503, data: Data(), installed: "1.0.0") == .failed)
        print("Opt-in update checks handle newer, current, malformed and missing releases")
        var dateSettings = Preferences()
        var calendar = Calendar.civic(in: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
        calendar.locale = Locale(identifier: "en_VN")
        let december = calendar.parseDate("2026-12-23")!
        precondition(dateSettings.menuDate(on: december, calendar: calendar).text == "Wed, 23 Dec")
        precondition(dateSettings.menuDate(on: calendar.parseDate("2027-01-01")!, calendar: calendar).text == "Fri, 1 Jan")
        var vietnamese = calendar
        vietnamese.locale = Locale(identifier: "vi_VN")
        precondition(dateSettings.menuDate(on: december, calendar: vietnamese).text == "Thứ 4, 23 thg 12")
        let repeated = dateSettings.menuDate(on: calendar.parseDate("2026-11-11")!, calendar: vietnamese)
        precondition(repeated.text == "Thứ 4, 11 thg 11")
        precondition(repeated.dayRange == NSRange(location: "Thứ 4, ".utf16.count, length: 2))
        dateSettings.showMonth = false
        precondition(dateSettings.menuDate(on: december, calendar: calendar).text == "Wed, 23")
        dateSettings.showMonth = true
        dateSettings.showWeekday = false
        precondition(dateSettings.menuDate(on: december, calendar: calendar).text == "23 Dec")
        dateSettings.showMonth = false
        precondition(dateSettings.menuDate(on: december, calendar: calendar).text == "23")
        let thursday = calendar.parseDate("2026-12-24")!
        for style in [MenuDateStyle.text, .outline, .filled, .none] {
            dateSettings.iconStyle = style
            for (weekday, month, full, hidden) in [(true, true, "Thu, 24 Dec", "Thu Dec"),
                                                    (false, true, "24 Dec", "Dec"),
                                                    (true, false, "Thu, 24", "Thu"),
                                                    (false, false, "24", "")] {
                dateSettings.showWeekday = weekday
                dateSettings.showMonth = month
                let label = dateSettings.menuDate(on: thursday, calendar: calendar)
                precondition(label.text == (style == .none ? hidden : full))
                precondition(label.dayRange == (style == .none ? nil : NSRange(location: weekday ? 5 : 0, length: 2)))
            }
        }
        for (value, style) in [0: MenuDateStyle.none, 1: .outline, 2: .filled] {
            let legacy = try JSONDecoder().decode(MenuDateStyle.self, from: Data(String(value).utf8))
            precondition(legacy == style)
        }
        print("Menu date format, optional labels and saved badge style passed")

        let demo = Planner(demo: true)
        precondition(Array(demo.highlightedColumns.rangeView) == [5..<7])
        demo.settings.firstWeekday = 1
        precondition(Array(demo.highlightedColumns.rangeView) == [0..<1, 6..<7])
        demo.settings.highlightDays = [2, 4, 6]
        precondition(Array(demo.highlightedColumns.rangeView) == [1..<2, 3..<4, 5..<6])
        for first in 1...7 {
            demo.settings.firstWeekday = first
            for weekly in [false, true] {
                demo.weekMode = weekly
                let days = demo.grid.prefix(7).map { demo.calendar.component(.weekday, from: $0) }
                precondition(days == demo.orderedWeekdays)
                precondition(Set(demo.highlightedColumns.map { days[$0] }) == demo.settings.highlightDays)
            }
        }
        demo.settings.highlightDays = []
        precondition(demo.highlightedColumns.isEmpty)
        print("Weekday bands follow the configured days and week start in both views")

        checkWeekdayHolidays(demo)
        let finder = Planner(demo: true)
        finder.navigate(.search)
        finder.findTime(FreeTimeQuery(day: finder.today, minutes: 45))
        precondition(finder.screen == .freeTime && finder.availableSlots().count == 3)
        let slot = finder.availableSlots()[0]
        precondition(finder.calendar.component(.hour, from: slot.start) == 10)
        finder.create(in: slot)
        precondition(finder.screen == .add && finder.draft?.start == slot.start && finder.draft?.end == slot.end)
        precondition(finder.draft?.sourceID == "work")
        finder.back()
        precondition(finder.screen == .freeTime && finder.draft == nil)
        finder.settings.selected = []
        precondition(finder.availableSlots().isEmpty)
        finder.settings.selected = nil
        finder.loading = true
        precondition(finder.availableSlots().isEmpty)
        finder.loading = false
        finder.snapshot.allowsEvents = false
        precondition(finder.availableSlots().isEmpty)
        finder.create(in: slot)
        precondition(finder.draft == nil)
        finder.back()
        precondition(finder.screen == .search)
        print("Free time respects access, visibility, loading, drafts and cancellation")

        let id = "calimo.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: id)!
        defer { defaults.removePersistentDomain(forName: id) }
        let initial = Preferences.load(from: defaults)
        precondition(initial.theme == .system && initial.darkTheme == .blackGlass)
        defaults.set(2, forKey: "ThemePreference")
        defaults.set(["local"], forKey: "SelectedCalendars")
        defaults.set(1, forKey: "WeekStartDOW")
        defaults.set(45, forKey: "ShowEventDays")
        defaults.set("HH:mm", forKey: "ClockFormat")
        let store = MemoryCalendar()
        let p = Planner(defaults: defaults, service: store)
        precondition(p.settings.theme == .dark && p.settings.days == 31)
        precondition(p.settings.selected == ["local"] && p.settings.firstWeekday == 2 && p.settings.clock == "HH:mm")
        p.settings.theme = .light
        precondition(Preferences.load(from: defaults).theme == .light)
        precondition(Preferences.load(from: defaults).darkTheme == .blackGlass)
        for theme in CalendarTheme.darkChoices {
            p.settings.darkTheme = theme
            p.settings.theme = .system
            let saved = Preferences.load(from: defaults)
            precondition(saved.theme == .system && saved.darkTheme == theme)
            precondition(saved.clock == "HH:mm" && saved.selected == ["local"])
            p.settings.theme = .light
            precondition(Preferences.load(from: defaults).darkTheme == theme)
            p.settings.theme = .system
        }
        precondition(p.settings.defaultCalendarID == nil && p.settings.transparency == nil)
        p.settings.transparency = 0.75
        p.settings.eventDuration = 45
        precondition(Preferences.load(from: defaults).eventDuration == 45)
        p.create()
        precondition(p.draft?.end.timeIntervalSince(p.draft!.start) == 2700)
        p.back()
        p.settings.defaultCalendarID = "cloud"
        let restored = Preferences.load(from: defaults)
        precondition(restored.transparency == 0.75 && restored.defaultCalendarID == "cloud")
        p.snapshot.sources = [
            Source(id: "local", title: "Local", kind: .event, writable: true, color: .iris, isDefault: true),
            Source(id: "cloud", title: "iCloud · Home", kind: .event, writable: true, color: .iris)
        ]
        var newEvent = Draft(kind: .event, day: p.selection, calendar: p.calendar)
        p.chooseSource(for: &newEvent)
        precondition(newEvent.sourceID.isEmpty) // The preferred calendar is hidden.
        p.settings.selected = nil
        p.chooseSource(for: &newEvent)
        precondition(newEvent.sourceID == "cloud")
        p.settings.defaultCalendarID = nil
        p.chooseSource(for: &newEvent)
        precondition(newEvent.sourceID == "local")
        p.settings.selected = ["local"]
        precondition(defaults.integer(forKey: "ThemePreference") == 2)
        print("Isolated defaults migration and theme persistence passed")

        p.refresh()
        try await Task.sleep(for: .milliseconds(120))
        p.refresh()
        try await settle(p)
        try await Task.sleep(for: .milliseconds(380))
        precondition(p.snapshot.sources.map(\.id) == ["local"])
        print("Delayed refresh rejection passed")
        p.suspendAgenda()
        precondition(p.agenda.all.isEmpty && p.almanac.dates.isEmpty && !p.loading)
        p.refresh()
        try await Task.sleep(for: .milliseconds(120))
        precondition(p.almanac.dates.isEmpty && !p.loading)
        p.resumeAgenda()
        try await settle(p)
        precondition(p.almanac.dates[p.today] != nil)
        print("Suspended agenda skips full refreshes and resumes on demand")

        let initialDay = p.selection
        p.move(.year, 2)
        p.select(initialDay)
        try await settle(p)
        precondition(p.almanac.dates[initialDay] != nil)
        print("Rapid jump away and back passed")

        p.create(text: "Remind me to walk tomorrow 9am")
        var value = p.draft!
        precondition(value.title == "walk" && value.valid && value.kind == .reminder)
        p.save(value)
        try await settle(p)
        let first = p.snapshot.items.first!
        p.inspect(first)
        p.settings.selected = []
        precondition(p.snapshot.items.isEmpty && p.detail == nil && p.screen == .calendar)
        precondition(!p.agenda.all.contains(first))
        try await settle(p)
        precondition(p.snapshot.items.isEmpty)
        p.settings.selected = ["local"]
        try await settle(p)
        precondition(p.snapshot.items.first == first)
        print("Hidden calendar entries removed immediately and restored after reselection")
        p.toggle(first)
        try await settle(p)
        precondition(p.snapshot.items.first?.completed == true)
        p.undo()
        try await settle(p)
        precondition(p.snapshot.items.first?.completed == false)
        p.redo()
        try await settle(p)
        precondition(p.snapshot.items.first?.completed == true)
        p.delete(p.snapshot.items.first!, following: false)
        try await settle(p)
        precondition(p.snapshot.items.isEmpty)
        print("Reminder create, complete, undo, redo and delete passed")

        value.cadence = .daily
        p.save(value)
        try await settle(p)
        let recurring = p.snapshot.items.first!
        let before = await store.writes
        p.toggle(recurring)
        precondition(p.pending == recurring)
        p.undo()
        let after = await store.writes
        precondition(p.pending == nil && before == after)
        p.redo()
        await p.flushPending()
        try await settle(p)
        let saved = await store.writes
        precondition(saved == before + 1 && p.pending == nil)
        print("Repeating reminder cancellation and commit passed")

        var appointment = Draft(kind: .event, day: p.today, calendar: p.calendar)
        appointment.title = "Book club"
        appointment.sourceID = "local"
        p.save(appointment)
        try await settle(p)
        precondition(p.snapshot.items.contains { $0.title == appointment.title })
        p.undo()
        try await settle(p)
        precondition(!p.snapshot.items.contains { $0.title == appointment.title })
        p.redo()
        try await settle(p)
        let original = p.snapshot.items.first { $0.title == appointment.title }!
        var change = Draft(editing: original)
        change.title = "Book club at 5"
        p.save(change)
        try await settle(p)
        precondition(p.snapshot.items.contains { $0.title == change.title })
        p.save(change)
        for _ in 0..<50 where p.isSaving { try await Task.sleep(for: .milliseconds(10)) }
        precondition(p.error != nil)
        p.error = nil
        try await settle(p)
        p.delete(p.snapshot.items.first { $0.key == original.key }!, following: false)
        try await settle(p)
        precondition(!p.snapshot.items.contains { $0.key == original.key })
        print("Event create, undo, redo, edit, rejection of an outdated edit and deletion passed")

        let month = EKRecurrenceRule(recurrenceWith: .monthly, interval: 2, end: EKRecurrenceEnd(occurrenceCount: 4))
        let rule = CalendarService.recurrence(month, calendar: p.calendar)
        precondition(rule?.interval == 2 && rule?.frequency == .monthly && rule?.end.occurrences == 4)
        print("EventKit recurrence translation passed")
    }
}
