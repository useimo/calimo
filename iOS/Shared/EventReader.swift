import EventKit
import UIKit

/// The app requests permission. The widget can read only after that grant.
actor EventReader {
    static let shared = EventReader()
    private lazy var store = EKEventStore()

    func writableCalendars() -> [Source] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return Self.writableCalendars(in: store)
    }

    static func writableCalendars(in store: EKEventStore) -> [Source] {
        let defaultID = store.defaultCalendarForNewEvents?.calendarIdentifier
        return store.calendars(for: .event).filter(\.allowsContentModifications).map { calendar in
            Source(id: calendar.calendarIdentifier, title: calendar.accountAndName,
                   kind: .event, writable: true, color: calendar.rgb, isDefault: calendar.calendarIdentifier == defaultID)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func agenda(from date: Date, days: Int, calendar: Calendar) -> Agenda? {
        let start = calendar.startOfDay(for: date)
        let end = calendar.adding(.day, days, to: start)
        guard let items = events(in: start..<end) else { return nil }
        return Agenda(entries: items, during: start..<end, today: date, calendar: calendar)
    }

    func search(_ term: String, in range: Range<Date>) -> [Entry] {
        guard !term.isEmpty else { return [] }
        return (events(in: range, matching: term) ?? []).sorted { $0.start < $1.start }
    }

    private func events(in range: Range<Date>, matching term: String? = nil) -> [Entry]? {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        let predicate = store.predicateForEvents(withStart: range.lowerBound, end: range.upperBound, calendars: nil)
        var items = [Entry]()
        for event in store.events(matching: predicate) {
            guard !Task.isCancelled else { return nil }
            guard event.status != .canceled, let id = event.eventIdentifier,
                  let start = event.startDate, let end = event.endDate, end >= start else { continue }
            let title = event.title ?? String(localized: "Untitled")
            // Match private fields in memory without copying them into widget timelines or search results.
            if let term, !Entry.matches(term, title: title, notes: event.notes, location: event.location, url: event.url) {
                continue
            }
            items.append(Entry(key: id, kind: .event, title: title, start: start, end: end,
                               allDay: event.isAllDay, sourceID: event.calendar?.calendarIdentifier ?? "",
                               color: event.calendar?.rgb ?? .iris,
                               writable: event.calendar?.allowsContentModifications == true))
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        return items
    }
}

extension EKCalendar {
    var accountAndName: String { "\(source.title) · \(title)" }

    var rgb: RGB {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard let cgColor, UIColor(cgColor: cgColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        else { return .iris }
        return RGB(red: red, green: green, blue: blue)
    }
}
