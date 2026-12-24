import Foundation

/// Only carry the rows that may be displayed into each WidgetKit entry.
struct WidgetDay: Sendable {
    struct Preview: Identifiable, Sendable {
        let date: Date
        let dots: [RGB]
        var id: Date { date }
    }

    static let previewDays = 3
    let date: Date
    let hasAccess: Bool
    let events: [Entry]
    let total: Int
    let nextDays: [Preview]

    init(date: Date, agenda: Agenda?, calendar: Calendar) {
        self.date = date
        hasAccess = agenda != nil
        let start = calendar.startOfDay(for: date)
        let items = agenda?.days[start] ?? []
        nextDays = (1...Self.previewDays).map { offset in
            let day = calendar.adding(.day, offset, to: start)
            return Preview(date: day, dots: agenda?.days[day]?.calendarDots.map(\.color) ?? [])
        }
        total = items.count
        // Prefer a meeting in progress or the next appointment on small surfaces.
        // Keep all-day events and the most recently finished items available too.
        let upcoming = items.filter { !$0.allDay && $0.end > date }
        let allDay = items.filter(\.allDay)
        let finished = items.filter { !$0.allDay && $0.end <= date }.sorted { $0.end > $1.end }
        events = Array((upcoming + allDay + finished).prefix(3))
    }

    static func timeline(from now: Date, agenda: Agenda?, calendar: Calendar) -> [WidgetDay] {
        let start = calendar.startOfDay(for: now)
        let tomorrow = calendar.adding(.day, 1, to: start)
        let today = agenda?.days[start] ?? []
        let changes = today.filter { !$0.allDay }.flatMap { [$0.start, $0.end] }
            .filter { $0 > now && $0 < tomorrow }
        // Preload midnight even if WidgetKit delays the next refresh. Bound the
        // number of snapshots for busy calendars with many overlapping meetings.
        let dates = [now] + Set(changes).sorted().prefix(24) + [tomorrow]
        return dates.map { WidgetDay(date: $0, agenda: agenda, calendar: calendar) }
    }
}
