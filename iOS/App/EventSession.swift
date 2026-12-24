import EventKit
import Foundation

/// The form holds a value copy. Resolve the exact occurrence again before a
/// write so that an edit arriving from another device cannot be overwritten.
@MainActor
struct EventSession: Identifiable {
    let id = UUID()
    let draft: Draft
    let calendars: [Source]
    let calendarName: String
    let usesSystemActions: Bool
    let hasAlerts: Bool
    private let store: EKEventStore

    init?(store: EKEventStore, day: Date, calendar: Calendar, duration: Int, preferredID: String) {
        self.store = store
        calendars = EventReader.writableCalendars(in: store)
        guard !calendars.isEmpty else { return nil }
        var value = Draft(kind: .event, day: day, calendar: calendar)
        value.end = calendar.adding(.minute, duration, to: value.start)
        if preferredID.isEmpty {
            value.sourceID = calendars.first(where: \.isDefault)?.id ?? calendars[0].id
        } else {
            // Ask for an explicit choice if the preferred iCloud calendar went away.
            value.sourceID = calendars.first(where: { $0.id == preferredID })?.id ?? ""
        }
        draft = value
        calendarName = ""
        usesSystemActions = false
        hasAlerts = false
    }

    init?(store: EKEventStore, item: Entry, calendar: Calendar) {
        guard let event = Self.occurrence(item, in: store, calendar: calendar),
              let source = event.calendar else { return nil }
        self.store = store
        calendarName = source.accountAndName
        calendars = EventReader.writableCalendars(in: store)
        let original = Self.snapshot(event, source: source)
        draft = Draft(editing: original)
        usesSystemActions = original.recurring || event.hasAttendees || event.organizer != nil
        hasAlerts = event.hasAlarms
    }

    private static func occurrence(_ item: Entry, in store: EKEventStore, calendar: Calendar) -> EKEvent? {
        let start = calendar.startOfDay(for: item.start)
        let end = calendar.adding(.day, 1, to: start)
        let query = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: query).first {
            $0.eventIdentifier == item.key && $0.startDate == item.start && $0.status != .canceled
        }
    }

    private static func snapshot(_ event: EKEvent, source: EKCalendar) -> Entry {
        Entry(key: event.eventIdentifier, kind: .event, title: event.title ?? "",
              start: event.startDate, end: event.endDate, allDay: event.isAllDay,
              sourceID: source.calendarIdentifier, color: source.rgb, location: event.location ?? "",
              notes: event.notes ?? "", url: event.url, recurring: event.hasRecurrenceRules || event.isDetached,
              modified: event.lastModifiedDate, writable: source.allowsContentModifications)
    }

    private func resolve(_ original: Entry, in calendar: Calendar) throws -> EKEvent {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw EventIssue.unavailable }
        store.reset()
        guard let event = Self.occurrence(original, in: store, calendar: calendar),
              let source = event.calendar, Self.snapshot(event, source: source) == original else { throw EventIssue.changed }
        return event
    }

    private func prepare(_ value: Draft, in calendar: Calendar) throws -> EKEvent {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw EventIssue.unavailable }
        let event: EKEvent
        if let original = draft.original {
            event = try resolve(original, in: calendar)
            guard !usesSystemActions, original.writable else { throw EventIssue.unavailable }
        } else {
            event = EKEvent(eventStore: store)
        }
        guard let destination = store.calendar(withIdentifier: value.sourceID),
              destination.allowedEntityTypes.contains(.event), destination.allowsContentModifications
        else { throw EventIssue.unavailable }
        let dates = value.dates(in: calendar)
        event.calendar = destination
        event.title = value.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.original == nil || value.allDay != draft.allDay || value.start != draft.start || value.end != draft.end {
            event.isAllDay = value.allDay
            event.startDate = dates.start
            event.endDate = dates.end
        }
        if value.location != draft.location { event.location = value.location.isEmpty ? nil : value.location }
        if value.notes != draft.notes { event.notes = value.notes.isEmpty ? nil : value.notes }
        if value.url != draft.url { event.url = value.url.isEmpty ? nil : URL(string: value.url) }
        if value.replaceAlerts {
            event.alarms = nil
            if let minutes = value.alertMinutes {
                event.addAlarm(EKAlarm(relativeOffset: Double((value.allDay ? 540 : 0) - minutes) * 60))
            }
        }
        if let frequency = value.cadence.frequency {
            event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: frequency, interval: 1, end: nil))
        }
        return event
    }

    func save(_ value: Draft, in calendar: Calendar) throws {
        guard value.valid, !usesSystemActions, draft.original?.writable != false else { throw EventIssue.unavailable }
        let event = try prepare(value, in: calendar)
        try store.save(event, span: .thisEvent, commit: true)
    }

    func delete(in calendar: Calendar) throws {
        guard let item = draft.original, item.writable, !usesSystemActions else { throw EventIssue.unavailable }
        try store.remove(resolve(item, in: calendar), span: .thisEvent, commit: true)
    }

    func systemEvent(editing value: Draft?, in calendar: Calendar) throws -> SystemEvent {
        if let value {
            return SystemEvent(store: store, event: try prepare(value, in: calendar), showDetails: false)
        }
        guard let original = draft.original else { throw EventIssue.unavailable }
        return SystemEvent(store: store, event: try resolve(original, in: calendar), showDetails: true)
    }
}

private enum EventIssue: LocalizedError {
    case changed, unavailable

    var errorDescription: String? {
        switch self {
        case .changed: String(localized: "This event has changed or was removed. Please try again.")
        case .unavailable: String(localized: "This calendar is unavailable. Check calendar access and choose a writable calendar.")
        }
    }
}

private extension Cadence {
    var frequency: EKRecurrenceFrequency? {
        switch self {
        case .none: nil
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        }
    }
}
