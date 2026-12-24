import Foundation

/// Only standalone duration queries enter the finder. A titled sentence still
/// goes through the ordinary event or reminder editor.
struct FreeTimeQuery: Equatable, Sendable {
    let day: Date
    let minutes: Int

    static func parse(_ input: String, on selection: Date, now: Date, calendar: Calendar) -> Self? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let match = text.wholeMatch(of: /(?:(?:find|free|tìm|rảnh)\s+)?([1-9]\d{0,2})\s*(minutes?|mins?|m|phút|hours?|hrs?|h|giờ)(?:\s+(.+))?/),
              let value = Int(match.1) else { return nil }
        let minutes = value * (match.2.hasPrefix("h") || match.2 == "giờ" ? 60 : 1)
        guard (1...480).contains(minutes) else { return nil }
        var day = selection
        if let token = match.3 {
            let date = String(token)
            if let exact = calendar.parseDate(date) {
                day = exact
            } else {
                guard date.wholeMatch(of: /(?:today|tomorrow|hôm nay|ngày mai|mai|(?:next |on )?(?:sunday|monday|tuesday|wednesday|thursday|friday|saturday|chủ nhật|thứ hai|thứ ba|thứ tư|thứ năm|thứ sáu|thứ bảy))/) != nil else { return nil }
                day = QuickEntry.draft(date, on: selection, calendar: calendar, now: now).start
            }
        }
        return Self(day: calendar.startOfDay(for: day), minutes: minutes)
    }
}

struct FreeTime: Equatable, Sendable {
    var minutes = 30
    var days = 1
    var startHour = 9
    var endHour = 17
    var buffer = 0
    var zones: Set<String> = []
    var weekdaysOnly = false

    /// Search absolute intervals on a quarter-hour grid. Working hours apply
    /// to the local civil day in *each* selected city, including date changes.
    func suggestions(from day: Date, now: Date, events: [Entry], calendar: Calendar) -> [DateInterval] {
        guard (1...480).contains(minutes), (1...7).contains(days), (0...60).contains(buffer),
              (0..<24).contains(startHour), (1...24).contains(endHour), startHour < endHour else { return [] }
        let duration = TimeInterval(minutes * 60)
        let padding = TimeInterval(buffer * 60)
        let calendars = [calendar] + zones.compactMap { id in
            TimeZone(identifier: id).map { Calendar.civic(in: $0) }
        }
        let first = calendar.startOfDay(for: day)
        let limit = calendar.adding(.day, days, to: first)
        let busy = events.compactMap { event -> Range<Date>? in
            guard event.kind == .event, !event.isFree, event.end > event.start else { return nil }
            let start = event.start.addingTimeInterval(-padding)
            let end = event.end.addingTimeInterval(padding)
            return end > first && start < limit ? start..<end : nil
        }.sorted { $0.lowerBound < $1.lowerBound }

        var index = 0
        var choices: [[DateInterval]] = []
        for date in calendar.days(from: first, count: days) {
            let tomorrow = calendar.adding(.day, 1, to: date)
            guard tomorrow > now else { continue }
            var slots: [DateInterval] = []
            var candidate = date
            while candidate.addingTimeInterval(duration) <= tomorrow {
                defer { candidate.addTimeInterval(15 * 60) }
                guard candidate >= now else { continue }
                let end = candidate.addingTimeInterval(duration)
                while index < busy.count && busy[index].upperBound <= candidate { index += 1 }
                if index < busy.count && busy[index].lowerBound < end { continue }
                guard calendars.allSatisfy({ covers(candidate, end, in: $0) }) else { continue }
                slots.append(DateInterval(start: candidate, end: end))
            }
            if !slots.isEmpty { choices.append(slots) }
            if choices.count == 3 { break }
        }
        // Prefer different days, then spread the remaining offers across the
        // available time. Never offer two overlapping alternatives.
        var result = choices.compactMap(\.first)
        for slots in choices where result.count < 3 {
            guard let start = slots.first?.end,
                  let last = slots.last, last.start >= start else { continue }
            if result.count == 1 {
                let between = slots.filter { $0.start >= start && $0.end <= last.start }
                if !between.isEmpty { result.append(between[between.count / 2]) }
            }
            result.append(last)
        }
        return result.sorted { $0.start < $1.start }
    }

    private func covers(_ start: Date, _ end: Date, in calendar: Calendar) -> Bool {
        if weekdaysOnly && calendar.isDateInWeekend(start) { return false }
        let midnight = calendar.startOfDay(for: start)
        let tomorrow = calendar.adding(.day, 1, to: midnight)
        guard end <= tomorrow, calendar.component(.hour, from: start) >= startHour else { return false }
        if endHour == 24 { return true }
        guard let close = calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: midnight,
                                        matchingPolicy: .nextTime, repeatedTimePolicy: .first) else { return false }
        return end <= close
    }
}
