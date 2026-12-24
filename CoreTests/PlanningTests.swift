import Foundation
import Testing
@testable import CalimoCore

private let home = Calendar.civic(in: TimeZone(identifier: "America/Los_Angeles")!)
private let monday = home.parseDate("2027-03-15")!
private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    home.adding(.minute, hour * 60 + minute, to: monday)
}

private func event(_ name: String, _ start: Date, _ end: Date, free: Bool = false, allDay: Bool = false) -> Entry {
    Entry(key: name, kind: .event, title: name, start: start, end: end, allDay: allDay,
          sourceID: name, writable: true, isFree: free)
}

@Test func safeLinksPreserveTheOuterURL() {
    let prefix = "https://nam01.safelinks.protection.outlook.com/?url="
    let direct = "https://teams.microsoft.com/meet/123"
    let wrapped = prefix + "https%3A%2F%2Fteams.microsoft.com%2Fmeet%2F123%3Fa%3D2%26b%3D3&data=example"
    #expect(Meeting.link(in: [direct])?.absoluteString == direct)
    #expect(Meeting.link(in: ["Join (\(wrapped))."])?.absoluteString == wrapped)
    for bad in ["http://zoom.us/j/1", "https://fakezoom.us/j/1", "https://zoom.us.bad.net/j/1",
                "https://guest@zoom.us/j/1", "https://zoom.us:8080/j/1", wrapped] {
        #expect(Meeting.link(in: [prefix + bad]) == nil)
    }
    #expect(Meeting.link(in: [wrapped + "&url=https://example.org"]) == nil)
    #expect(Meeting.link(in: [wrapped.replacingOccurrences(of: "outlook.com", with: "outlook.com.fake.org")]) == nil)
}

@Test func timedAndAllDayDeadlines() {
    let task = Entry(key: "a", kind: .reminder, title: "Call", start: at(9), end: at(9))
    var today = task
    today.key = "b"
    today.start = monday
    today.allDay = true
    var done = task
    done.completed = true
    var future = task
    future.projected = true
    var agenda = Agenda(entries: [task, today], today: at(8), calendar: home)
    #expect(agenda.overdue.isEmpty)
    #expect(agenda.nextDeadline == at(9))
    agenda.updateDeadlines(at: at(9), calendar: home)
    #expect(agenda.overdue == [task])
    #expect(agenda.nextDeadline == nil)
    #expect(task.isOverdue(at: at(13), calendar: home))
    #expect(!future.isOverdue(at: at(13), calendar: home))
    #expect(!done.isOverdue(at: at(13), calendar: home))
    #expect(!today.isOverdue(at: at(23, 59), calendar: home))
    agenda.updateDeadlines(at: at(24), calendar: home)
    #expect(agenda.overdue == [task, today])
    agenda.updateDeadlines(at: at(8), calendar: home)
    #expect(agenda.overdue.isEmpty)
}

@Test func dotsPrioritizeDistinctWritableSources() {
    var holiday = event("Holiday", monday, at(24), allDay: true)
    holiday.writable = false
    let work = event("Work", at(9), at(10))
    let personal = event("Personal", at(11), at(12))
    let school = event("School", at(12), at(13))
    let day = [holiday, work, work, personal]
    #expect(day.calendarDots == [work, personal, holiday])
    #expect((day + [school]).calendarDots == [work, personal, school])
    #expect([work, work].calendarDots == [work])
}

@Test func thirdAlertAndDuration() {
    var value = Draft(kind: .event, day: monday, calendar: home, now: monday, duration: 45)
    value.title = "Call"
    value.sourceID = "test"
    value.alertMinutes = 0
    value.secondAlertMinutes = 15
    value.thirdAlertMinutes = 60
    #expect(value.valid && value.chosenAlerts == [0, 15, 60])
    #expect(value.end.timeIntervalSince(value.start) == 2700)
    value.thirdAlertMinutes = 0
    #expect(!value.valid)
    let explicit = QuickEntry.draft("Meet 2pm for 15m", on: monday, calendar: home, now: monday, duration: 45)
    #expect(explicit.end == at(14, 15))
    #expect(QuickEntry.draft("Meet 2pm", on: monday, calendar: home, now: monday, duration: 45).end == at(14, 45))
}

@Test func freeTimeParsesOnlyStandaloneRequests() {
    func parse(_ text: String) -> FreeTimeQuery? {
        .parse(text, on: monday, now: monday, calendar: home)
    }
    #expect(parse("45 minutes tomorrow") == FreeTimeQuery(day: at(24), minutes: 45))
    #expect(parse("Tìm 45 phút ngày mai") == parse("45m tomorrow"))
    #expect(parse("1h Friday") == parse("60 phút thứ sáu"))
    #expect(parse("2 hours 2027-03-23") == FreeTimeQuery(day: at(24 * 8), minutes: 120))
    #expect(parse("30m") == FreeTimeQuery(day: monday, minutes: 30))
    for text in ["0 minutes", "9h", "30m 2027-02-29", "Remind me in 30m", "Lunch tomorrow for 45m", "45m run"] {
        #expect(parse(text) == nil)
    }
}

@Test func overlappingMeetingsAndBuffers() {
    let busy = [event("b", at(10), at(11)), event("a", at(8), at(10, 30)),
                event("c", at(12, 5), at(13)), event("free", at(9), at(16), free: true),
                Entry(key: "r", kind: .reminder, title: "Task", start: at(11), end: at(12))]
    let finder = FreeTime(minutes: 45, endHour: 14, buffer: 5)
    let results = finder.suggestions(from: monday, now: at(8), events: busy, calendar: home)
    #expect(results == [DateInterval(start: at(11, 15), end: at(12)), DateInterval(start: at(13, 15), end: at(14))])
    #expect(finder.suggestions(from: monday, now: at(13, 16), events: busy, calendar: home).isEmpty)
    let noBuffer = FreeTime(minutes: 60, endHour: 12)
    #expect(noBuffer.suggestions(from: monday, now: at(8), events: busy, calendar: home).first?.start == at(11))
}

@Test func allDayOvernightWeekendsAndPastDates() {
    let busy = [event("off", monday, at(24), allDay: true), event("overnight", at(21), at(34))]
    let finder = FreeTime(minutes: 45, days: 7, weekdaysOnly: true)
    #expect(FreeTime().suggestions(from: monday, now: monday, events: busy, calendar: home).isEmpty)
    let slots = finder.suggestions(from: monday, now: at(7), events: busy, calendar: home)
    #expect(slots.map(\.start) == [at(34), at(57), at(81)])
    #expect(finder.suggestions(from: monday, now: at(24 * 5), events: [], calendar: home).isEmpty)
    #expect(FreeTime().suggestions(from: monday, now: at(24), events: [], calendar: home).isEmpty)
    let free = FreeTime().suggestions(from: monday, now: at(9, 1), events: [], calendar: home)
    #expect(free.first?.start == at(9, 15))
    #expect(free.count == 3)
    for (a, b) in zip(free, free.dropFirst()) { #expect(a.end <= b.start) }
}

@Test func localHoursInEachTimeZoneAcrossDST() {
    let usa = FreeTime(minutes: 60, zones: ["America/New_York"])
    #expect(usa.suggestions(from: monday, now: monday, events: [], calendar: home).last?.end == at(14))
    let distant = FreeTime(zones: ["Asia/Ho_Chi_Minh"])
    #expect(distant.suggestions(from: monday, now: monday, events: [], calendar: home).isEmpty)
    let overnight = FreeTime(minutes: 60, startHour: 0, endHour: 4)
    for (day, hours) in [("2027-03-14", 3), ("2027-11-07", 5)] {
        let start = home.parseDate(day)!
        let slots = overnight.suggestions(from: start, now: start, events: [], calendar: home)
        #expect(slots.count == 3)
        #expect(slots.last?.end == start.addingTimeInterval(Double(hours * 3600)))
        #expect(slots.allSatisfy { $0.duration == 3600 })
    }
}
