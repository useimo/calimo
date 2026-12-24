import Foundation
import Testing
@testable import CalimoCore

@Test func menuBarDateOnWidgets() throws {
    var calendar = Calendar.civic(in: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
    let day = try #require(calendar.parseDate("2026-11-11"))
    calendar.locale = Locale(identifier: "en_US")
    #expect(calendar.menuDate(on: day).text == "Wed, 11 Nov")
    calendar.locale = Locale(identifier: "vi_VN")
    let label = calendar.menuDate(on: day)
    #expect(label.text == "Thứ 4, 11 thg 11")
    #expect(label.dayRange == NSRange(location: "Thứ 4, ".utf16.count, length: 2))
}

@Test func widgetWeekAcrossNewYear() throws {
    var calendar = Calendar.civic(in: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
    calendar.locale = Locale(identifier: "vi_VN")
    let date = try #require(calendar.parseDate("2027-01-01"))
    for first in [1, 2] {
        calendar.firstWeekday = first
        let week = calendar.days(from: calendar.weekStart(date), count: 7)
        let days = week.map { calendar.component(.day, from: $0) }
        #expect(days == (first == 1 ? [27, 28, 29, 30, 31, 1, 2] : [28, 29, 30, 31, 1, 2, 3]))
        let columns = calendar.weekendColumns(week)
        #expect(columns == IndexSet(first == 1 ? [0, 6] : [5, 6]))
        #expect(calendar.weekendColumns(calendar.monthDays(date)) == columns)
        for day in week {
            let link = try #require(calendar.dateLink(for: day))
            #expect(calendar.resolve(link) == day)
        }
    }
}

@Test func widgetEventChangesAndRollover() throws {
    let calendar = Calendar.civic(in: TimeZone(identifier: "America/Los_Angeles")!)
    let day = try #require(calendar.parseDate("2026-03-08"))
    let tomorrow = try #require(calendar.parseDate("2026-03-09"))
    func hour(_ h: Int) -> Date { calendar.adding(.hour, h, to: day) }
    func event(_ name: String, _ start: Date, _ end: Date, allDay: Bool = false) -> Entry {
        Entry(key: name, kind: .event, title: name, start: start, end: end, allDay: allDay)
    }
    let items = [
        event("Overnight", hour(-1), hour(3)), event("Starts later", hour(4), hour(5)),
        event("All day", day, tomorrow, allDay: true), event("Earlier", hour(0), hour(1)),
        event("Tomorrow", tomorrow, hour(24)), event("Yesterday", hour(-2), day)
    ]
    let agenda = Agenda(entries: items, during: day..<hour(47), today: day, calendar: calendar)
    let timeline = WidgetDay.timeline(from: hour(2), agenda: agenda, calendar: calendar)
    #expect(timeline.map(\.date) == [hour(2), hour(3), hour(4), hour(5), tomorrow])
    #expect(timeline.first?.events.map(\.title) == ["Overnight", "Starts later", "All day"])
    #expect(timeline.first?.total == 4)
    #expect(timeline[1].events.map(\.title) == ["Starts later", "All day", "Overnight"])
    #expect(timeline[3].events.map(\.title) == ["All day", "Starts later", "Overnight"])
    #expect(timeline.last?.events.map(\.title) == ["Tomorrow"])
    #expect(tomorrow == hour(23))
}

@Test func upcomingDaysRespectMidnightAndIncludeOnlyDots() throws {
    let calendar = Calendar.civic(in: TimeZone(identifier: "America/Los_Angeles")!)
    let start = try #require(calendar.parseDate("2026-03-07"))
    let days = calendar.days(from: start, count: 6)
    let overnight = Entry(key: "1", kind: .event, title: "Overnight", start: days[1], end: days[3])
    let last = (0...4).map { index in
        Entry(key: "extra\(index)", kind: .event, title: "Sample", start: days[4], end: days[5], color: .coral)
    }
    let agenda = Agenda(entries: [overnight] + last, during: start..<days[5], today: start, calendar: calendar)
    let snapshots = WidgetDay.timeline(from: start, agenda: agenda, calendar: calendar)
    #expect(snapshots[0].nextDays.map(\.date) == Array(days[1...3]))
    #expect(snapshots[0].nextDays.map(\.dots) == [[.iris], [.iris], []])
    #expect(snapshots[1].nextDays.map(\.date) == Array(days[2...4]))
    #expect(snapshots[1].nextDays.map(\.dots) == [[.iris], [], [.coral, .coral, .coral]])
    #expect(WidgetDay(date: start, agenda: nil, calendar: calendar).nextDays.allSatisfy { $0.dots.isEmpty })
}

@Test func widgetWithoutAccessOrEvents() {
    let calendar = Calendar.civic()
    let empty = WidgetDay.timeline(from: .now, agenda: Agenda(), calendar: calendar)
    let locked = WidgetDay.timeline(from: .now, agenda: nil, calendar: calendar)
    #expect(empty.count == 2 && locked.count == 2)
    #expect(empty.allSatisfy { $0.hasAccess && $0.events.isEmpty })
    #expect(locked.allSatisfy { !$0.hasAccess && $0.events.isEmpty })
}

@Test func busyWidgetDayKeepsMidnightAndCountsEvents() throws {
    let calendar = Calendar.civic(in: TimeZone(identifier: "America/Los_Angeles")!)
    let day = try #require(calendar.parseDate("2026-11-01"))
    let tomorrow = try #require(calendar.parseDate("2026-11-02"))
    let events = (0..<40).map { index in
        let start = calendar.adding(.minute, 30 * index, to: day)
        return Entry(key: String(index), kind: .event, title: "Meeting \(index)", start: start,
                     end: calendar.adding(.minute, 30, to: start))
    }
    let agenda = Agenda(entries: events, during: day..<tomorrow, today: day, calendar: calendar)
    let timeline = WidgetDay.timeline(from: day, agenda: agenda, calendar: calendar)
    #expect(timeline.first?.total == 40)
    #expect(timeline.first?.events.count == 3)
    #expect(timeline.count == 26)
    #expect(Set(timeline.map(\.date)).count == timeline.count)
    #expect(timeline.last?.date == tomorrow)
    #expect(timeline.last?.total == 0)
    #expect(tomorrow.timeIntervalSince(day) == 25 * 3600)
}
