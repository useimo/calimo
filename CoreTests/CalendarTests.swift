import Foundation
import Testing
@testable import CalimoCore

private let calendar = Calendar.civic(in: TimeZone(identifier: "America/Los_Angeles")!, startOfWeek: 2)
private func date(_ text: String) -> Date { calendar.parseDate(text)! }

@Test func appearances() {
    #expect(Appearance.allCases.map(\.rawValue) == ["System", "Glass", "Dark Glass"])
    #expect(Appearance.system.forcedDark == nil)
    #expect(Appearance.light.forcedDark == false)
    #expect(Appearance.dark.forcedDark == true)
    #expect(Appearance.system.resolved(systemDark: false) == .light)
    #expect(Appearance.system.resolved(systemDark: true) == .blackGlass)
    #expect(Appearance.dark.resolved(systemDark: false) == .blackGlass)
    #expect(Appearance.dark.resolved(systemDark: true, darkTheme: .light) == .blackGlass)
    #expect(CalendarTheme.darkChoices == [.blackGlass, .smokeGray, .midnight, .indigo])
    for theme in CalendarTheme.darkChoices {
        #expect(Appearance.system.resolved(systemDark: false, darkTheme: theme) == .light)
        #expect(Appearance.system.resolved(systemDark: true, darkTheme: theme) == theme)
        for systemDark in [false, true] {
            #expect(Appearance.light.resolved(systemDark: systemDark, darkTheme: theme) == .light)
            #expect(Appearance.dark.resolved(systemDark: systemDark, darkTheme: theme) == theme)
        }
    }
}

@Test func glassTransparency() {
    #expect(Appearance.transparency(nil, reduceTransparency: false, increasedContrast: false) == 0.6)
    #expect(Appearance.transparency(0, reduceTransparency: false, increasedContrast: false) == 0)
    #expect(Appearance.transparency(0.7, reduceTransparency: false, increasedContrast: false) == 0.7)
    #expect(Appearance.transparency(-0.1, reduceTransparency: false, increasedContrast: false) == 0)
    #expect(Appearance.transparency(1.2, reduceTransparency: false, increasedContrast: false) == 1)
    #expect(Appearance.transparency(1, reduceTransparency: true, increasedContrast: false) == 0)
    #expect(Appearance.transparency(1, reduceTransparency: false, increasedContrast: true) == 0)
}

@Test func choosingMonthsAndYears() {
    let end = date("2028-01-31")
    #expect(calendar.dayInMonth(year: 2028, month: 2, preserving: end) == date("2028-02-29"))
    #expect(calendar.dayInMonth(year: 2027, month: 2, preserving: date("2028-02-29")) == date("2027-02-28"))
    #expect(calendar.dayInMonth(year: 2027, month: 4, preserving: end) == date("2027-04-30"))
    #expect(calendar.dayInMonth(year: 2031, month: 9, preserving: date("2027-03-14")) == date("2031-09-14"))
    #expect(calendar.dayInMonth(year: 2028, month: 13, preserving: end) == nil)
}

@Test func gridAndLinks() throws {
    let day = date("2027-01-01")
    let grid = calendar.monthDays(day)
    #expect(grid.first == date("2026-12-28"))
    #expect(grid.count == 42)
    #expect(calendar.isoWeek(forRow: grid[0]) == 53)
    #expect(calendar.monthDays(day, weeks: 10).count == 70)
    let link = try #require(calendar.dateLink(for: day))
    #expect(calendar.resolve(link) == day)
    #expect(calendar.parseDate("2026-02-29") == nil)
    #expect(calendar.resolve(URL(string: "foo://date/2020-01-01")!) == nil)
    #expect(calendar.resolve(URL(string: "calimo://date/now")!, now: day) == day)
    #expect(calendar.days(from: date("2026-03-07"), count: 4)[2] == date("2026-03-09"))
}

@Test func vietnameseCivilDates() {
    for zone in ["Asia/Ho_Chi_Minh", "Pacific/Auckland", "America/Los_Angeles", "UTC"] {
        let cal = Calendar.civic(in: TimeZone(identifier: zone)!)
        let lunar = LunarCalendar()
        func label(_ string: String) -> String { lunar.day(on: cal.parseDate(string)!, in: cal).short }
        #expect(label("2027-02-06") == "1/1")
        #expect(label("2025-07-25") == "1/6*")
        #expect(label("1985-03-21") == "1/2*")
        #expect(label("1985-01-21") == "1/1")
        #expect(label("2054-05-07") == "30/3")
        #expect(label("2026-09-25") == "15/8")
    }
}

@Test func holidaysAndBirthdays() {
    let dates = LunarAlmanac(from: date("2025-07-25"), count: 2, calendar: calendar)
    var birthday = Anniversary(title: "Bà", day: 1, month: 6)
    #expect(Agenda.localDates(dates, holidays: true, anniversaries: [birthday]).isEmpty)
    birthday.includeLeap = true
    #expect(Agenda.localDates(dates, holidays: true, anniversaries: [birthday]).count == 1)
    let tet = LunarAlmanac(from: date("2027-02-06"), count: 1, calendar: calendar)
    #expect(Agenda.localDates(tet, holidays: true, anniversaries: []).first?.title == "Tết Nguyên Đán")
}

@Test func distinctItemsAndMidnight() {
    let days = calendar.days(from: date("2026-03-07"), count: 5)
    let trip = Entry(key: "trip", kind: .event, title: "Trip", start: days[0], end: days[2])
    let task = Entry(key: "task", kind: .reminder, title: "Buy trà", start: days[1], end: days[1])
    let view = Agenda(entries: [trip, task, task], during: days[0]..<days[4], today: days[2], calendar: calendar)
    #expect(view.days[days[1]]?.count == 2)
    #expect(view.days[days[2]] == nil)
    #expect(view.overdue == [task])
    #expect(view.all.count == 2)
    #expect(task.matches("tra"))
}

@Test func eventSearchUsesLocalizedTextAndLinks() {
    let day = date("2027-01-01")
    let event = Entry(key: "1", kind: .event, title: "Họp nhóm", start: day, end: day,
                      location: "Đà Nẵng", notes: "Cà phê", url: URL(string: "https://example.org/agenda"))
    for term in ["HỌP", "nhom", "Nang", "ca phe", "agenda"] {
        #expect(event.matches(term))
    }
    #expect(!event.matches("lunch"))
    #expect(!Entry.matches("agenda", title: event.title, notes: nil, location: nil, url: nil))
}

@Test func futureRemindersAreReadOnly() {
    let start = calendar.adding(.hour, 9, to: date("2026-03-07"))
    let due = Entry(key: "1", kind: .reminder, title: "Run", start: start, end: start, writable: true)
    let rule = Calendar.RecurrenceRule.daily(calendar: calendar, end: .afterOccurrences(4))
    let later = due.future(rule, during: start..<date("2026-03-14"))
    #expect(later.count == 3)
    #expect(later.allSatisfy { $0.projected && !$0.writable && calendar.component(.hour, from: $0.start) == 9 })
}

@Test func meetingWindow() {
    let meeting = Meeting.link(in: ["Notes (https://abc.zoom.us/j/101?pwd=x)."])
    #expect(meeting?.absoluteString == "https://abc.zoom.us/j/101?pwd=x")
    #expect(Meeting.link(in: ["https://meet.google.com.fake.org/call", "http://zoom.us/j/1"]) == nil)
    let start = date("2026-10-06")
    let row = Entry(key: "1", kind: .event, title: "Team", start: start, end: start.addingTimeInterval(600), meeting: meeting)
    #expect(!row.joinable(at: start.addingTimeInterval(-901)))
    #expect(row.joinable(at: start.addingTimeInterval(-900)))
    #expect(!row.joinable(at: row.end))
}

@Test func bilingualEntry() {
    let now = date("2026-12-23")
    let lunch = QuickEntry.draft("Lunch tomorrow at 12:30 for 45m", on: now, calendar: calendar, now: now)
    #expect(lunch.title == "Lunch")
    #expect(lunch.start == date("2026-12-24").addingTimeInterval(45000))
    #expect(lunch.end.timeIntervalSince(lunch.start) == 2700)
    let task = QuickEntry.draft("nhắc gọi mẹ ngày mai lúc 9h", on: now, calendar: calendar, now: now)
    #expect(task.title == "gọi mẹ")
    #expect(task.kind == .reminder)
    #expect(task.start == date("2026-12-24").addingTimeInterval(32400))
    let friday = QuickEntry.draft("Review Friday 3pm", on: now, calendar: calendar, now: now)
    #expect(friday.start == date("2026-12-25").addingTimeInterval(54000))
}

@Test func focusCycle() {
    let now = date("2026-04-01")
    var timer = Countdown(minutes: 25, focus: true, now: now)
    timer.togglePause(now.addingTimeInterval(10))
    #expect(timer.remaining(now.addingTimeInterval(120)) == 1490)
    timer.togglePause(now.addingTimeInterval(130))
    #expect(timer.finish.timeIntervalSince(now) == 1620)
    let rest = timer.next(at: timer.finish)
    #expect(rest?.stage == .rest)
    #expect(rest?.seconds == 300)
    #expect(rest?.next(at: rest!.finish)?.stage == .focus)
    #expect(Countdown(minutes: 1, focus: false, now: now).next(at: now.addingTimeInterval(60)) == nil)
}

@Test func timelineDoesNotOverlap() {
    let zero = date("2027-04-04")
    func item(_ start: Int, _ end: Int) -> Entry {
        Entry(key: String(start), kind: .event, title: "Block", start: zero.addingTimeInterval(Double(start * 60)),
              end: zero.addingTimeInterval(Double(end * 60)))
    }
    let entries = [item(650, 670), item(600, 645), item(605, 630), item(624, 710), item(710, 770)]
    let layout = TimelineBlock.layout(items: entries, on: zero, in: calendar)
    #expect(layout.map(\.laneCount) == [3,3,3,3,1])
    #expect(layout.map(\.lane) == [0,1,2,0,0])
    let clipped = TimelineBlock.layout(items: [item(-30, 40), item(1380, 1520)], on: zero, in: calendar)
    #expect(clipped.first?.startMinute == 0)
    #expect(clipped.last?.endMinute == 1440)
}

@Test func midnightAndAllDayConversion() {
    let start = date("2026-03-08")
    var draft = Draft(kind: .event, day: start, calendar: calendar)
    draft.allDay = true
    let dates = draft.dates(in: calendar)
    #expect(dates.start == start)
    #expect(dates.end == date("2026-03-09"))
    #expect(dates.end.timeIntervalSince(start) == 23 * 3600)
    #expect(!draft.valid)
    draft.title = "Visit"
    draft.sourceID = "family"
    #expect(draft.valid)
}

@Test func monthEndsAndLeapYears() {
    let start = date("2026-01-31")
    let due = Entry(key: "1", kind: .reminder, title: "Last", start: start, end: start)
    let rule = Calendar.RecurrenceRule.monthly(calendar: calendar, end: .afterOccurrences(3), matchingPolicy: .strict)
    let projected = due.future(rule, during: start..<date("2026-07-01"))
    #expect(projected.map(\.start) == [date("2026-03-31"), date("2026-05-31")])
    let leap = date("2024-02-29")
    let yearly = Calendar.RecurrenceRule.yearly(calendar: calendar, matchingPolicy: .strict)
    let birthdays = Entry(key: "2", kind: .reminder, title: "Leap", start: leap, end: leap)
    #expect(birthdays.future(yearly, during: leap..<date("2030-01-01")).map(\.start) == [date("2028-02-29")])
}

@Test func boundedSeriesKeepsItsOriginalCount() {
    let start = date("2026-01-01")
    let task = Entry(key: "finite", kind: .reminder, title: "Course", start: start, end: start, recurring: true)
    let daily = Calendar.RecurrenceRule.daily(calendar: calendar, end: .afterOccurrences(3))
    let lateWindow = date("2026-02-01")..<date("2026-04-01")
    #expect(task.future(daily, during: lateWindow).isEmpty)
    let weekly = Calendar.RecurrenceRule.weekly(calendar: calendar, interval: 2, end: .afterOccurrences(4))
    #expect(task.future(weekly, during: lateWindow).map(\.start) == [date("2026-02-12")])
    let completed = Entry(key: "done", kind: .reminder, title: "Course", start: start, end: start,
                          completed: true, recurring: true)
    #expect(completed.future(weekly, during: lateWindow).isEmpty)
}

@Test func worldClocksKeepTheirZones() {
    let now = ISO8601DateFormatter().date(from: "2027-02-06T02:20:00Z")!
    let home = Calendar.civic(in: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
    let format = Locale(identifier: "en_GB")
    let west = WorldClock(now, zone: calendar.timeZone, home: home, locale: format)
    let east = WorldClock(now, zone: TimeZone(identifier: "Asia/Tokyo")!, home: home, locale: format)
    #expect(west.time == "18:20")
    #expect(west.dayOffset == -1)
    #expect(east.time == "11:20")
    #expect(east.dayOffset == 0)
    #expect(WorldClock(now, zone: home.timeZone, home: calendar).dayOffset == 1)
}

@Test func moveMultiDayEventAcrossDST() {
    var trip = Draft(kind: .event, day: date("2026-03-07"), calendar: calendar)
    trip.allDay = true
    trip.start = date("2026-03-07")
    trip.end = date("2026-03-10")
    trip.moveStart(to: date("2026-04-10"), in: calendar)
    #expect(trip.dates(in: calendar).end == date("2026-04-13"))
    trip.moveStart(to: date("2026-10-31"), in: calendar)
    #expect(trip.dates(in: calendar).end == date("2026-11-03"))
}

@Test func repeatAndAlertValidation() {
    var input = Draft(kind: .reminder, day: date("2027-01-01"), calendar: calendar)
    input.title = "Study"
    input.sourceID = "private"
    input.cadence = .daily
    input.repeatCount = 4
    input.alertMinutes = 15
    input.secondAlertMinutes = 60
    #expect(input.valid && input.chosenAlerts == [15,60])
    input.secondAlertMinutes = 15
    #expect(!input.valid)
    input.secondAlertMinutes = nil
    input.repeatUntil = date("2027-01-20")
    #expect(!input.valid)
    input.repeatCount = nil
    #expect(input.valid)
}

@Test func relativeAndRepeatedQuickEntry() {
    let now = date("2026-12-23").addingTimeInterval(23 * 3600 + 50 * 60)
    let walk = QuickEntry.draft("Remind me to walk in 20 minutes", on: date("2027-01-01"), calendar: calendar, now: now)
    #expect(walk.start == date("2026-12-24").addingTimeInterval(600))
    #expect(!walk.allDay && walk.title == "walk")
    let soon = QuickEntry.draft("Nhắc gọi mẹ sau 2 giờ nữa", on: now, calendar: calendar, now: now)
    #expect(soon.title == "gọi mẹ" && soon.start == now.addingTimeInterval(7200))
    let lesson = QuickEntry.draft("Guitar Friday 4pm every 2 weeks for 5 times", on: now, calendar: calendar, now: now)
    #expect(lesson.cadence == .weekly && lesson.interval == 2 && lesson.repeatCount == 5)
    #expect(lesson.title == "Guitar")
    let meet = QuickEntry.draft("Coffee with Mai 9am", on: now, calendar: calendar, now: now)
    #expect(meet.title == "Coffee with Mai")
    let lessonVN = QuickEntry.draft("Đọc sách mỗi ngày lúc 9h 10 lần", on: now, calendar: calendar, now: now)
    #expect(lessonVN.title == "Đọc sách" && lessonVN.cadence == .daily && lessonVN.repeatCount == 10)
}
