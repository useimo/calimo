import AppKit
import Observation
import UserNotifications

enum Screen: Equatable {
    case calendar, months, years, settings, timer, add, search, freeTime, detail, anniversary, shortcuts, about
}

@MainActor @Observable
final class Planner {
    let demo: Bool
    let updates: ReleaseChecker
    private let service: any CalendarBackend
    private let defaults: UserDefaults
    var settings: Preferences {
        didSet {
            guard settings != oldValue else { return }
            if demo {
                loadExamples()
                settingsChanged?(oldValue)
                return
            }
            defaults.set(try? JSONEncoder().encode(settings), forKey: Preferences.field)
            if settings.selected != oldValue.selected {
                filterPrivateItems()
            }
            if settings.selected != oldValue.selected || settings.completed != oldValue.completed ||
                settings.nextMeeting != oldValue.nextMeeting ||
                settings.firstWeekday != oldValue.firstWeekday || settings.holidays != oldValue.holidays ||
                settings.anniversaries != oldValue.anniversaries { refresh() }
            if settings.anniversaries != oldValue.anniversaries { scheduleAlerts() }
            settingsChanged?(oldValue)
        }
    }
    var selection: Date
    var focusedMonth: Date
    var hovered: Date?
    var weekMode = false {
        didSet {
            if weekMode != oldValue {
                hovered = nil
                resize?()
            }
        }
    }
    var gridHeightLimit: CGFloat?
    var bannerHeight: CGFloat = 0
    var now: Date
    var screen = Screen.calendar
    var prior = Screen.calendar
    var snapshot = CalendarSnapshot()
    var agenda = Agenda()
    var almanac = LunarAlmanac(from: Date(), count: 0, calendar: .civic())
    var draft: Draft?
    var detail: Entry?
    var anniversary: Anniversary?
    var isSaving = false
    var loading = false
    var notice: String? { didSet { resize?() } }
    var error: String?
    var recording = false
    var showOffset = false { didSet { resize?() } }
    var searchQuery = ""
    var finder = FreeTime()
    private var slotDraftID: UUID?
    var lastRefresh: Date?
    var latestMeeting: Entry? { didSet { meetingChanged?() } }
    var meetingChanged: (() -> Void)?
    var settingsChanged: ((Preferences) -> Void)?
    var resize: (() -> Void)?
    var hide: (() -> Void)?
    var openDate: ((Date) -> Void)?
    var undoTitle: String?
    var redoTitle: String?
    @ObservationIgnored private var undoBlock: (() -> Void)?
    @ObservationIgnored private var redoBlock: (() -> Void)?
    @ObservationIgnored private var agendaSuspended = false
    @ObservationIgnored private var refreshJob: Task<Void, Never>?
    @ObservationIgnored private var requestedRange: Range<Date>?
    @ObservationIgnored private var notificationJob: Task<Void, Never>?
    @ObservationIgnored private var pendingJob: Task<Void, Never>?
    private(set) var pending: Entry? { didSet { resize?() } }
    private var lastChime: Date?

    init(demo: Bool = false, defaults: UserDefaults = .standard, service: any CalendarBackend = CalendarService()) {
        self.service = service
        self.demo = demo
        self.defaults = defaults
        updates = ReleaseChecker(defaults: defaults, version: ReleaseChecker.installedVersion)
        var prefs = demo ? Preferences() : Preferences.load(from: defaults)
        let cal = Calendar.civic(startOfWeek: prefs.firstWeekday)
        let when = demo ? cal.parseDate("2027-02-06")!.addingTimeInterval(9 * 3600 + 20 * 60) : Date()
        if demo {
            prefs.lunar = true
            prefs.holidays = true
            prefs.firstWeekday = 2
        }
        settings = prefs
        now = when
        selection = cal.startOfDay(for: when)
        focusedMonth = cal.startOfDay(for: when)
        if demo { loadExamples() }
    }

    var calendar: Calendar { .civic(startOfWeek: settings.firstWeekday) }
    var today: Date { calendar.startOfDay(for: now) }
    var displayDate: Date { hovered ?? selection }
    var choosingDate: Bool { screen == .months || screen == .years }
    var showsWeek: Bool { weekMode && !choosingDate }
    var visibleWeeks: Int { choosingDate ? 6 : settings.weeks }
    var yearPage = 0
    var firstVisibleYear: Int {
        let decade = calendar.component(.year, from: focusedMonth) / 10 * 10
        return min(9988, max(1, decade + yearPage * 12))
    }
    var orderedWeekdays: [Int] {
        let first = calendar.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
    var highlightedColumns: IndexSet {
        let days = orderedWeekdays
        return IndexSet(days.indices.filter { settings.highlightDays.contains(days[$0]) })
    }

    func weekdayHoliday(on day: Date) -> Entry? {
        guard let holiday = agenda.days[day]?.first(where: { item in
            item.kind == .holiday ||
                (item.kind == .event && item.allDay && snapshot.holidayCalendars.contains(item.sourceID))
        }), !calendar.isDateInWeekend(day) else { return nil }
        return holiday
    }

    var grid: [Date] {
        if showsWeek { return calendar.days(from: calendar.weekStart(selection), count: 7) }
        return calendar.monthDays(focusedMonth, weeks: visibleWeeks)
    }

    func choosePeriod(month: Int? = nil, year: Int? = nil) {
        let cal = calendar
        let year = year ?? cal.component(.year, from: focusedMonth)
        let month = month ?? cal.component(.month, from: focusedMonth)
        if let day = cal.dayInMonth(year: year, month: month, preserving: selection) {
            select(day)
            navigate(.calendar)
        }
    }

    func select(_ day: Date, refocus: Bool = true) {
        hovered = nil
        let target = calendar.startOfDay(for: day)
        selection = target
        if refocus || !grid.contains(target) { focusedMonth = target }
        // Check the window being loaded as well as the last published one.
        // A rapid jump away and back must invalidate the intermediate request.
        let from = calendar.adding(.day, -45, to: target)
        let through = calendar.adding(.day, 100, to: target)
        if demo {
            if almanac.dates[through] == nil || almanac.dates[from] == nil { loadExamples() }
        } else if requestedRange?.contains(through) != true || requestedRange?.contains(from) != true {
            refresh()
        }
    }

    func move(_ unit: Calendar.Component, _ distance: Int) {
        select(calendar.adding(unit, distance, to: selection))
    }

    func navigate(_ screen: Screen) {
        hovered = nil
        yearPage = 0
        recording = false
        if screen == .search && self.screen != .detail && self.screen != .anniversary && self.screen != .freeTime {
            searchQuery = ""
            refresh()
        }
        self.screen = screen
        resize?()
    }

    func back() {
        if screen == .calendar { hide?(); return }
        if screen == .add, let slotDraftID, draft?.id == slotDraftID { navigate(.freeTime) }
        else if screen == .freeTime { navigate(.search) }
        else if screen == .about || screen == .shortcuts { navigate(.settings) }
        else if screen == .detail || screen == .anniversary { navigate(prior) }
        else { navigate(.calendar) }
        slotDraftID = nil
        draft = nil
        detail = nil
        anniversary = nil
    }

    func join(_ item: Entry) {
        guard !demo, item.joinable(at: now, includeEnded: settings.allowEnded),
              let url = item.meeting else { return }
        if NSWorkspace.shared.open(url) { hide?() }
        else { error = tr("Could not open the meeting link.") }
    }

    func edit(_ item: Entry) {
        guard item.writable, !item.projected else { return }
        if item.kind.isLocal { inspect(item); return }
        draft = Draft(editing: item)
        navigate(.add)
    }

    func inspect(_ item: Entry) {
        prior = screen
        if item.kind == .anniversary, let a = settings.anniversaries.first(where: { $0.id.uuidString == item.key }) {
            anniversary = a
            navigate(.anniversary)
        } else {
            detail = item
            navigate(.detail)
        }
    }

    func checkAccess(events: Bool, reminders: Bool) {
        guard !demo, snapshot.allowsEvents != events || snapshot.allowsReminders != reminders else { return }
        snapshot.allowsEvents = events
        snapshot.allowsReminders = reminders
        snapshot.sources.removeAll { $0.kind == .event ? !events : !reminders }
        filterPrivateItems()
        refresh()
    }

    // Never wait for a fresh EventKit query to remove data the user just hid.
    private func filterPrivateItems() {
        let visible = Set(snapshot.sources.map(\.id)).filter { settings.selected?.contains($0) ?? true }
        snapshot.items.removeAll { !visible.contains($0.sourceID) }
        if let latestMeeting, !visible.contains(latestMeeting.sourceID) { self.latestMeeting = nil }
        if let detail, !detail.kind.isLocal && !visible.contains(detail.sourceID) { back() }
        if let item = draft?.original, !visible.contains(item.sourceID) { back() }
        if let pending, !visible.contains(pending.sourceID) {
            pendingJob?.cancel()
            self.pending = nil
        }
        if pending == nil { clearHistory() }
        let local = Agenda.localDates(almanac, holidays: settings.holidays, anniversaries: settings.anniversaries)
        let range = calendar.adding(.day, -95, to: selection)..<calendar.adding(.day, 130, to: selection)
        agenda = Agenda(entries: snapshot.items + local, during: range, today: now, calendar: calendar)
    }

    func suspendAgenda() {
        guard !demo, !agendaSuspended else { return }
        agendaSuspended = true
        requestedRange = nil
        lastRefresh = nil
        loading = false
        snapshot.items = []
        agenda = Agenda()
        almanac = LunarAlmanac(from: now, count: 0, calendar: calendar)
        refresh()
    }

    func resumeAgenda() {
        guard agendaSuspended else { return }
        agendaSuspended = false
        refresh()
    }

    func refresh() {
        guard !demo else { loadExamples(); return }
        refreshJob?.cancel()
        let cal = calendar
        if agendaSuspended {
            guard settings.nextMeeting else { latestMeeting = nil; return }
            let range = today..<cal.adding(.day, 2, to: today)
            let selected = settings.selected
            refreshJob = Task {
                do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                let meetings = await service.meetings(range: range, selected: selected)
                if !Task.isCancelled { updateMeeting(in: meetings) }
            }
            return
        }
        let from = cal.adding(.day, -95, to: selection)
        let until = cal.adding(.day, 130, to: selection)
        let range = from..<until
        requestedRange = range
        let prefs = settings
        let today = today
        let instant = now
        loading = true
        refreshJob = Task {
            do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
            let snapshot = await service.snapshot(range: range, calendar: cal, selected: prefs.selected, completed: prefs.completed)
            guard !Task.isCancelled else { return }
            let (dates, index) = await Task.detached(priority: .userInitiated) {
                let dates = LunarAlmanac(from: from, count: 225, calendar: cal)
                let local = Agenda.localDates(dates, holidays: prefs.holidays, anniversaries: prefs.anniversaries)
                let index = Agenda(entries: snapshot.items + local, during: range, today: instant, calendar: cal)
                return (dates, index)
            }.value
            guard !Task.isCancelled else { return }
            self.snapshot = snapshot
            almanac = dates
            agenda = index
            if now != instant { agenda.updateDeadlines(at: now, calendar: cal) }
            lastRefresh = Date()
            loading = false
            if !prefs.nextMeeting || !snapshot.allowsEvents { latestMeeting = nil }
            else if range.contains(today), range.contains(cal.adding(.day, 1, to: today)) {
                updateMeeting(in: index.all)
            } else {
                let upcoming = await service.meetings(range: today..<cal.adding(.day, 2, to: today),
                                                      selected: prefs.selected)
                if !Task.isCancelled { updateMeeting(in: upcoming) }
            }
        }
    }

    func updateMeeting(in items: [Entry]) {
        latestMeeting = items.filter { $0.meeting != nil && !$0.allDay && $0.end > now }
            .min { $0.start < $1.start }
    }

    func authorize(_ kind: EntryKind) {
        guard !demo else { return }
        Task {
            do {
                if try await service.authorize(kind) == false {
                    error = tr("Access is off. Enable it in System Settings → Privacy & Security.")
                }
            } catch { self.error = error.localizedDescription }
            refresh()
        }
    }

    private func loadExamples() {
        let cal = calendar
        let anchor = cal.parseDate("2027-02-06")!
        let first = cal.adding(.day, -95, to: selection)
        almanac = LunarAlmanac(from: first, count: 225, calendar: cal)
        let local = Agenda.localDates(almanac, holidays: settings.holidays, anniversaries: settings.anniversaries)
        let blue = RGB(red: 0.15, green: 0.48, blue: 0.96)
        let sources = [Source(id: "work", title: "Studio", kind: .event, writable: true, color: blue),
                       Source(id: "home", title: "Personal", kind: .reminder, writable: true, color: .coral)]
        func at(_ minutes: Int) -> Date { cal.adding(.minute, minutes, to: anchor) }
        var entries = [
            Entry(key: "a", kind: .event, title: tr("Design review"), start: at(570), end: at(600),
                  sourceID: "work", color: blue, location: "Google Meet", meeting: URL(string: "https://meet.google.com/example")),
            Entry(key: "b", kind: .reminder, title: tr("Call Grandma"), start: at(660), end: at(660),
                  sourceID: "home", color: .coral),
            Entry(key: "c", kind: .event, title: tr("Family lunch"), start: at(720), end: at(810), sourceID: "work", color: .iris)
        ]
        for offset in [-8,-4,-2,1,3,5,8,9,12,15,16,19,20] {
            let t = at(offset * 1440 + 840)
            entries.append(Entry(key: String(offset), kind: .event, title: tr("Coffee with Linh"),
                                 start: t, end: t.addingTimeInterval(2400), sourceID: "work",
                                 color: offset.isMultiple(of: 2) ? blue : .coral))
        }
        snapshot = CalendarSnapshot(sources: sources, items: entries, allowsEvents: true, allowsReminders: true)
        agenda = Agenda(entries: local + entries, during: first..<cal.adding(.day, 225, to: first), today: now, calendar: cal)
        updateMeeting(in: entries)
    }


    func writableSources(for kind: EntryKind) -> [Source] {
        snapshot.sources.filter { $0.kind == kind && $0.writable && (settings.selected?.contains($0.id) ?? true) }
    }

    func chooseSource(for draft: inout Draft) {
        let choices = writableSources(for: draft.kind)
        if draft.kind == .event, let preferred = settings.defaultCalendarID {
            // Never redirect an event to a different account when a calendar disappears.
            draft.sourceID = choices.first(where: { $0.id == preferred })?.id ?? ""
            return
        }
        draft.sourceID = choices.first(where: \.isDefault)?.id ?? choices.first?.id ?? ""
    }

    var visibleEventCalendars: [Source] {
        snapshot.sources.filter { $0.kind == .event && (settings.selected?.contains($0.id) ?? true) }
    }

    func findTime(_ query: FreeTimeQuery? = nil) {
        if let query {
            finder.minutes = query.minutes
            finder.days = 1
            select(query.day)
        }
        finder.zones.formIntersection(settings.zones)
        navigate(.freeTime)
    }

    func availableSlots() -> [DateInterval] {
        guard !loading, snapshot.allowsEvents, !visibleEventCalendars.isEmpty else { return [] }
        let visible = Set(visibleEventCalendars.map(\.id))
        let events = snapshot.items.filter { visible.contains($0.sourceID) }
        return finder.suggestions(from: selection, now: now, events: events, calendar: calendar)
    }

    func create(in slot: DateInterval) {
        guard availableSlots().contains(slot) else { return }
        var value = Draft(kind: .event, day: slot.start, calendar: calendar, now: now)
        value.start = slot.start
        value.end = slot.end
        chooseSource(for: &value)
        slotDraftID = value.id
        draft = value
        navigate(.add)
    }

    func create(_ kind: EntryKind = .event, text: String = "") {
        if kind == .anniversary {
            let day = almanac.dates[selection] ?? LunarCalendar().day(on: selection, in: calendar)
            prior = screen
            anniversary = Anniversary(title: "", day: day.day, month: day.month, includeLeap: day.leap)
            navigate(.anniversary)
            return
        }
        var item = text.isEmpty ? Draft(kind: kind, day: selection, calendar: calendar, now: now, duration: settings.eventDuration)
            : QuickEntry.draft(text, on: selection, calendar: calendar, now: now, duration: settings.eventDuration)
        chooseSource(for: &item)
        draft = item
        navigate(.add)
    }

    private func write(_ action: @escaping @MainActor () async throws -> Void) {
        guard !isSaving, !demo else { return }
        guard pending == nil else { notice = tr("Finish or undo the pending reminder first."); return }
        isSaving = true
        Task {
            defer { isSaving = false; refresh() }
            do { try await action() }
            catch { self.error = error.localizedDescription }
        }
    }

    func save(_ value: Draft) {
        write { [self] in
            let item = try await self.service.save(value, calendar: self.calendar)
            self.clearHistory()
            self.select(value.start)
            self.slotDraftID = nil
            if self.screen == .add { self.back() }
            if value.original == nil, let item, !item.recurring {
                self.registerUndo(tr("Create")) { [weak self] in
                    self?.write { [weak self] in
                        guard let self else { return }
                        try await self.service.remove(item, future: false, calendar: self.calendar)
                        self.redoTitle = tr("Create")
                        self.redoBlock = { [weak self] in self?.save(value) }
                    }
                }
            }
        }
    }

    func delete(_ item: Entry, following: Bool) {
        write { [self] in
            try await self.service.remove(item, future: following, calendar: self.calendar)
            self.clearHistory()
            if self.screen == .detail { self.back() }
        }
    }

    func toggle(_ item: Entry) {
        guard !demo, !isSaving, item.writable, !item.projected, item.kind == .reminder else { return }
        if pending?.id == item.id { undo(); return }
        if pending != nil { notice = tr("Finish or undo the pending reminder first."); return }
        if item.recurring && !item.completed {
            // EventKit advances the series on save. Give the user a reversible
            // interval before that point instead of deleting a synced copy.
            pending = item
            registerUndo(tr("Complete")) { [weak self] in
                self?.pendingJob?.cancel()
                self?.pending = nil
                self?.redoTitle = tr("Complete")
                self?.redoBlock = { [weak self] in self?.toggle(item) }
            }
            pendingJob = Task {
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
                await flushPending()
            }
        } else {
            write { [self] in
                if let changed = try await self.service.complete(item, calendar: self.calendar) {
                    self.registerUndo(tr("Complete")) { [weak self] in
                        self?.write { [weak self] in
                            guard let self, let previous = try await self.service.complete(changed, calendar: self.calendar) else { return }
                            self.redoTitle = tr("Complete")
                            self.redoBlock = { [weak self] in self?.toggle(previous) }
                        }
                    }
                }
            }
        }
    }

    func flushPending() async {
        guard let pending else { return }
        self.pending = nil
        isSaving = true
        defer { isSaving = false }
        undoTitle = nil
        undoBlock = nil
        do { _ = try await service.complete(pending, calendar: calendar) }
        catch { self.error = error.localizedDescription }
        refresh()
    }

    private func clearHistory() {
        undoTitle = nil
        redoTitle = nil
        undoBlock = nil
        redoBlock = nil
    }

    private func registerUndo(_ title: String, action: @escaping () -> Void) {
        undoTitle = title
        undoBlock = action
        redoBlock = nil
        redoTitle = nil
    }

    func undo() {
        guard let action = undoBlock, !isSaving else { return }
        undoBlock = nil
        undoTitle = nil
        action()
    }

    func redo() {
        guard let action = redoBlock, !isSaving else { return }
        redoBlock = nil
        redoTitle = nil
        action()
    }

    func tick(_ date: Date) {
        let cal = calendar
        let oldDay = today
        let newMinute = !cal.isDate(now, equalTo: date, toGranularity: .minute)
        let deadline = agenda.nextDeadline.map { $0 <= date } ?? false
        if date < now || deadline || !cal.isDate(date, inSameDayAs: now) {
            agenda.updateDeadlines(at: date, calendar: cal)
        }
        if newMinute || settings.countdown != nil || deadline || date < now { now = date }
        if newMinute {
            if !demo { updates.checkIfDue() }
            if today != oldDay {
                if selection == oldDay { select(today) }
                refresh()
                scheduleAlerts()
            }
            if settings.chime, cal.component(.minute, from: date) == 0, lastChime.map({ date.timeIntervalSince($0) > 60 }) ?? true {
                lastChime = date
                let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                let file = base?.appendingPathComponent("com.useimo.Calimo/beep.mp3")
                let sound = file.flatMap { NSSound(contentsOf: $0, byReference: false) } ?? NSSound(named: "Tink")
                sound?.play()
            }
            if let meeting = latestMeeting, meeting.end <= date { refresh() }
        }
        if let timer = settings.countdown, timer.remaining(date) == 0 {
            settings.countdown = timer.next(at: date)
            NSSound(named: "Glass")?.play()
            notice = tr(timer.stage.rawValue) + " · " + tr("Finished")
        }
    }

    func scheduleAlerts() {
        guard !demo else { return }
        notificationJob?.cancel()
        let alarms = settings.anniversaries.filter(\.alert)
        let cal = calendar
        let from = today
        notificationJob = Task {
            let center = UNUserNotificationCenter.current()
            let existing = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("lunar.") }
            guard !Task.isCancelled else { return }
            guard !alarms.isEmpty else {
                center.removePendingNotificationRequests(withIdentifiers: existing)
                return
            }
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    error = tr("Enable notifications in System Settings to receive anniversary alerts.")
                    return
                }
                let matches = await Task.detached {
                    let dates = LunarAlmanac(from: from, count: 800, calendar: cal)
                    return Agenda.localDates(dates, holidays: false, anniversaries: alarms).sorted { $0.start < $1.start }
                }.value
                guard !Task.isCancelled else { return }
                center.removePendingNotificationRequests(withIdentifiers: existing)
                for item in matches.filter({ $0.start.addingTimeInterval(32400) > Date() }).prefix(60) {
                    try Task.checkCancellation()
                    let content = UNMutableNotificationContent()
                    content.title = item.title
                    content.body = tr("Lunar anniversary") + " · " + item.notes
                    content.sound = .default
                    var components = cal.dateComponents([.day,.year,.month], from: item.start)
                    components.hour = 9
                    components.calendar = cal
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    try await center.add(UNNotificationRequest(identifier: "lunar." + item.id, content: content, trigger: trigger))
                }
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }
}
