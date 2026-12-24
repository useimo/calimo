import AppKit
import EventKit

enum StoreIssue: LocalizedError {
    case changed, unavailable, readOnly, invalid
    var errorDescription: String? {
        switch self {
        case .changed: tr("This item changed elsewhere. Refresh and open it again.")
        case .unavailable: tr("The calendar or list is no longer available.")
        case .readOnly: tr("This item is read-only.")
        case .invalid: tr("Check the title, calendar, dates and URL.")
        }
    }
}

struct CalendarSnapshot: Sendable {
    var sources: [Source] = []
    var items: [Entry] = []
    var holidayCalendars: Set<String> = []
    var allowsEvents = false
    var allowsReminders = false

    // EventKit supplies holiday feeds as regular calendars. Only match the calendar
    // name, never an individual event's title.
    static func hasHolidayName(_ title: String) -> Bool {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return name == "holidays" || name.hasSuffix(" holidays") || name.hasPrefix("holidays in ") ||
            name == "ngày lễ" || name.hasPrefix("ngày lễ ") ||
            name == "các ngày lễ" || name.hasPrefix("các ngày lễ ")
    }
}

protocol CalendarBackend: Sendable {
    func authorize(_ kind: EntryKind) async throws -> Bool
    func snapshot(range: Range<Date>, calendar: Calendar, selected: Set<String>?, completed: Bool) async -> CalendarSnapshot
    func meetings(range: Range<Date>, selected: Set<String>?) async -> [Entry]
    func save(_ draft: Draft, calendar: Calendar) async throws -> Entry?
    func remove(_ entry: Entry, future: Bool, calendar: Calendar) async throws
    func complete(_ entry: Entry, calendar: Calendar) async throws -> Entry?
}

// Keep EventKit identities, queries and writes off the main actor. Only immutable
// snapshots reach the views, even when an older refresh finishes late.
actor CalendarService: CalendarBackend {
    private lazy var store = EKEventStore()

    func authorize(_ kind: EntryKind) async throws -> Bool {
        if kind == .event { return try await store.requestFullAccessToEvents() }
        return try await store.requestFullAccessToReminders()
    }

    func snapshot(range: Range<Date>, calendar: Calendar, selected: Set<String>?, completed: Bool) async -> CalendarSnapshot {
        var snapshot = CalendarSnapshot()
        snapshot.allowsEvents = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        snapshot.allowsReminders = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        let calendars = snapshot.allowsEvents ? store.calendars(for: .event) : []
        let lists = snapshot.allowsReminders ? store.calendars(for: .reminder) : []
        for (kind, available) in [(EntryKind.event, calendars), (.reminder, lists)] where !available.isEmpty {
            let preferred = kind == .event ? store.defaultCalendarForNewEvents : store.defaultCalendarForNewReminders()
            for source in available {
                if kind == .event, source.isSubscribed || !source.allowsContentModifications,
                   CalendarSnapshot.hasHolidayName(source.title) {
                    snapshot.holidayCalendars.insert(source.calendarIdentifier)
                }
                snapshot.sources.append(Source(id: source.calendarIdentifier,
                                               title: "\(source.source.title) · \(source.title)",
                                               kind: kind, writable: source.allowsContentModifications,
                                               color: Self.color(source),
                                               isDefault: preferred?.calendarIdentifier == source.calendarIdentifier))
            }
        }
        let visible = calendars.filter { selected?.contains($0.calendarIdentifier) ?? true }
        if !visible.isEmpty {
            let query = store.predicateForEvents(withStart: range.lowerBound, end: range.upperBound, calendars: visible)
            snapshot.items = store.events(matching: query).compactMap(Self.eventEntry)
        }
        let enabled = lists.filter { selected?.contains($0.calendarIdentifier) ?? true }
        if !enabled.isEmpty {
            let due = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: range.upperBound, calendars: enabled)
            snapshot.items += await reminders(due, range: range, calendar: calendar)
            if completed {
                let done = store.predicateForCompletedReminders(withCompletionDateStarting: range.lowerBound,
                                                                ending: nil, calendars: enabled)
                snapshot.items += await reminders(done, range: range, calendar: calendar)
            }
        }
        return snapshot
    }

    func meetings(range: Range<Date>, selected: Set<String>?) -> [Entry] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let sources = store.calendars(for: .event).filter { selected?.contains($0.calendarIdentifier) ?? true }
        guard !sources.isEmpty else { return [] }
        let query = store.predicateForEvents(withStart: range.lowerBound, end: range.upperBound, calendars: sources)
        return store.events(matching: query).compactMap(Self.eventEntry).filter { $0.meeting != nil }
    }

    private func reminders(_ predicate: NSPredicate, range: Range<Date>, calendar: Calendar) async -> [Entry] {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                var result = [Entry]()
                for reminder in reminders ?? [] {
                    guard let item = Self.reminderEntry(reminder, calendar: calendar) else { continue }
                    result.append(item)
                    if let recurrence = reminder.recurrenceRules?.first, !reminder.isCompleted {
                        var local = calendar
                        if !item.allDay, let timeZone = reminder.dueDateComponents?.timeZone { local.timeZone = timeZone }
                        if let rule = Self.recurrence(recurrence, calendar: local) {
                            result += item.future(rule, during: range)
                        }
                    }
                }
                continuation.resume(returning: result)
            }
        }
    }

    static func recurrence(_ input: EKRecurrenceRule, calendar: Calendar) -> Calendar.RecurrenceRule? {
        typealias Rule = Calendar.RecurrenceRule
        let frequency: Rule.Frequency
        switch input.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly: frequency = .monthly
        case .yearly: frequency = .yearly
        @unknown default: return nil
        }
        var end = Rule.End.never
        if let until = input.recurrenceEnd {
            if let date = until.endDate { end = .afterDate(date) }
            else if until.occurrenceCount > 0 { end = .afterOccurrences(until.occurrenceCount) }
        }
        let week: [Locale.Weekday] = [.sunday,.monday,.tuesday,.wednesday,.thursday,.friday,.saturday]
        let weekdays: [Rule.Weekday] = (input.daysOfTheWeek ?? []).compactMap {
            let index = $0.dayOfTheWeek.rawValue - 1
            guard week.indices.contains(index) else { return nil }
            return $0.weekNumber == 0 ? .every(week[index]) : .nth($0.weekNumber, week[index])
        }
        var base = calendar
        if (1...7).contains(input.firstDayOfTheWeek) { base.firstWeekday = input.firstDayOfTheWeek }
        else { base.firstWeekday = 2 }
        return Rule(calendar: base, frequency: frequency, interval: max(1, input.interval), end: end,
                    matchingPolicy: frequency == .monthly || frequency == .yearly ? .strict : .nextTimePreservingSmallerComponents,
                    months: (input.monthsOfTheYear ?? []).map { Rule.Month($0.intValue) },
                    daysOfTheYear: input.daysOfTheYear?.map(\.intValue) ?? [],
                    daysOfTheMonth: input.daysOfTheMonth?.map(\.intValue) ?? [],
                    weeks: input.weeksOfTheYear?.map(\.intValue) ?? [], weekdays: weekdays,
                    setPositions: input.setPositions?.map(\.intValue) ?? [])
    }

    private static func color(_ source: EKCalendar) -> RGB {
        guard let cg = source.cgColor, let color = NSColor(cgColor: cg)?.usingColorSpace(.sRGB) else { return .iris }
        return RGB(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
    }

    private static func eventEntry(_ e: EKEvent) -> Entry? {
        guard let start = e.startDate, let end = e.endDate, let source = e.calendar,
              e.status != .canceled, let key = e.eventIdentifier else { return nil }
        let guests = e.attendees ?? []
        let response = guests.first(where: \.isCurrentUser)?.participantStatus
        guard response != .declined else { return nil }
        let link = Meeting.link(in: [e.url?.absoluteString ?? "", e.location ?? "", e.notes ?? ""])
        var entry = Entry(key: key, kind: .event, title: e.title ?? tr("Untitled"), start: start, end: end,
                     allDay: e.isAllDay, sourceID: source.calendarIdentifier, color: color(source),
                     location: e.location ?? "", notes: e.notes ?? "", url: e.url, meeting: link,
                     recurring: e.hasRecurrenceRules || e.isDetached, modified: e.lastModifiedDate,
                     writable: source.allowsContentModifications && e.birthdayContactIdentifier == nil)
        entry.organizer = e.organizer?.name
        entry.guests = guests.compactMap(\.name)
        if response == .pending { entry.invitation = .pending }
        else if response == .tentative || e.status == .tentative { entry.invitation = .tentative }
        entry.isFree = e.availability == .free
        populateDetails(&entry, item: e)
        return entry
    }

    private static func reminderEntry(_ r: EKReminder, calendar: Calendar) -> Entry? {
        guard var due = r.dueDateComponents, let source = r.calendar, due.day != nil else { return nil }
        let floating = due.hour == nil
        if floating { due.timeZone = calendar.timeZone }
        guard let start = calendar.date(from: due) else { return nil }
        var entry = Entry(key: r.calendarItemIdentifier, kind: .reminder, title: r.title ?? tr("Untitled"),
                     start: start, end: start, allDay: floating, sourceID: source.calendarIdentifier,
                     color: color(source), location: r.location ?? "", notes: r.notes ?? "", url: r.url,
                     completed: r.isCompleted, recurring: r.hasRecurrenceRules, modified: r.lastModifiedDate,
                     writable: source.allowsContentModifications)
        populateDetails(&entry, item: r)
        return entry
    }

    private static func populateDetails(_ entry: inout Entry, item: EKCalendarItem) {
        entry.timeZone = item.timeZone
        entry.alerts = (item.alarms ?? []).map { alert in
            if let date = alert.absoluteDate { return .absolute(date) }
            if alert.structuredLocation != nil { return .location }
            return .relative(Int(alert.relativeOffset / 60))
        }
        guard let rule = item.recurrenceRules?.first else { return }
        switch rule.frequency {
        case .daily: entry.cadence = .daily
        case .weekly: entry.cadence = .weekly
        case .monthly: entry.cadence = .monthly
        case .yearly: entry.cadence = .yearly
        @unknown default: break
        }
        entry.interval = rule.interval
        entry.repeatUntil = rule.recurrenceEnd?.endDate
        if let count = rule.recurrenceEnd?.occurrenceCount, count > 0 { entry.repeatCount = count }
    }

    private func resolve(_ entry: Entry, in calendar: Calendar) throws -> EKCalendarItem {
        guard entry.writable, !entry.projected else { throw StoreIssue.readOnly }
        let item: EKCalendarItem
        let snapshot: Entry?
        if entry.kind == .event {
            guard let source = store.calendar(withIdentifier: entry.sourceID) else { throw StoreIssue.unavailable }
            let query = store.predicateForEvents(withStart: entry.start.addingTimeInterval(-1),
                                                  end: entry.start.addingTimeInterval(1), calendars: [source])
            guard let e = store.events(matching: query).first(where: {
                $0.eventIdentifier == entry.key && $0.startDate == entry.start
            }) else { throw StoreIssue.changed }
            item = e
            snapshot = Self.eventEntry(e)
        } else {
            guard let r = store.calendarItem(withIdentifier: entry.key) as? EKReminder else { throw StoreIssue.changed }
            item = r
            snapshot = Self.reminderEntry(r, calendar: calendar)
        }
        guard let actual = snapshot, actual == entry else { throw StoreIssue.changed }
        return item
    }

    func save(_ draft: Draft, calendar: Calendar) throws -> Entry? {
        guard draft.valid, !draft.kind.isLocal, draft.original.map({ $0.kind == draft.kind }) ?? true
        else { throw StoreIssue.invalid }
        let isEvent = draft.kind == .event
        guard let source = store.calendar(withIdentifier: draft.sourceID),
              source.allowedEntityTypes.contains(isEvent ? .event : .reminder),
              source.allowsContentModifications else { throw StoreIssue.unavailable }
        let item: EKCalendarItem
        if let original = draft.original { item = try resolve(original, in: calendar) }
        else if isEvent { item = EKEvent(eventStore: store) }
        else { item = EKReminder(eventStore: store) }
        let span: EKSpan = draft.includeFuture ? .futureEvents : .thisEvent
        let dates = draft.dates(in: calendar)
        item.calendar = source
        item.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.notes = draft.notes.isEmpty ? nil : draft.notes
        item.location = draft.location.isEmpty ? nil : draft.location
        item.url = draft.url.isEmpty ? nil : URL(string: draft.url)
        if let event = item as? EKEvent {
            event.isAllDay = draft.allDay
            event.startDate = dates.start
            event.endDate = dates.end
        } else if let reminder = item as? EKReminder,
                  draft.original?.start != draft.start || draft.original?.allDay != draft.allDay {
            let units: Set<Calendar.Component> = draft.allDay ? [.year,.month,.day] : [.year,.month,.day,.hour,.minute,.timeZone]
            reminder.dueDateComponents = calendar.dateComponents(units, from: dates.start)
            if draft.original == nil || reminder.startDateComponents != nil {
                reminder.startDateComponents = reminder.dueDateComponents
            }
        }
        if draft.original == nil || draft.replaceRecurrence {
            item.recurrenceRules = nil
            let frequencies: [Cadence: EKRecurrenceFrequency] = [.daily: .daily, .weekly: .weekly, .monthly: .monthly, .yearly: .yearly]
            if let frequency = frequencies[draft.cadence] {
                let end = draft.repeatCount.map { EKRecurrenceEnd(occurrenceCount: $0) } ?? draft.repeatUntil.map {
                    EKRecurrenceEnd(end: calendar.adding(.day, 1, to: calendar.startOfDay(for: $0)).addingTimeInterval(-1))
                }
                item.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: frequency, interval: draft.interval, end: end))
            }
        }
        if draft.original == nil || draft.replaceAlerts {
            item.alarms = nil
            for lead in draft.chosenAlerts {
                let offset = Double((draft.allDay ? 540 : 0) - lead) * 60
                item.addAlarm(EKAlarm(relativeOffset: offset))
            }
        }
        do {
            if let event = item as? EKEvent {
                try store.save(event, span: span, commit: true)
                return Self.eventEntry(event)
            }
            guard let reminder = item as? EKReminder else { throw StoreIssue.invalid }
            try store.save(reminder, commit: true)
            return Self.reminderEntry(reminder, calendar: calendar)
        } catch {
            store.reset()
            throw error
        }
    }

    func remove(_ entry: Entry, future: Bool, calendar: Calendar) throws {
        let item = try resolve(entry, in: calendar)
        do {
            if let event = item as? EKEvent {
                try store.remove(event, span: future ? .futureEvents : .thisEvent, commit: true)
            } else if let reminder = item as? EKReminder {
                try store.remove(reminder, commit: true)
            }
        } catch {
            store.reset()
            throw error
        }
    }

    func complete(_ entry: Entry, calendar: Calendar) throws -> Entry? {
        guard let reminder = try resolve(entry, in: calendar) as? EKReminder else { throw StoreIssue.invalid }
        reminder.isCompleted = !entry.completed
        do { try store.save(reminder, commit: true) }
        catch { store.reset(); throw error }
        return Self.reminderEntry(reminder, calendar: calendar)
    }
}
