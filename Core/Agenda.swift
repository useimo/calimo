import Foundation

enum EntryKind: String, CaseIterable, Sendable {
    case event = "Event"
    case reminder = "Reminder"
    case anniversary = "Lunar anniversary"
    case holiday = "Holiday"

    var isLocal: Bool { self == .anniversary || self == .holiday }
}

enum Cadence: String, CaseIterable, Sendable {
    case none = "Never", daily = "Daily", weekly = "Weekly", monthly = "Monthly", yearly = "Yearly"
}

struct Source: Identifiable, Sendable, Hashable {
    var id: String
    var title: String
    var kind: EntryKind
    var writable: Bool
    var color: RGB
    var isDefault = false
}

struct RGB: Sendable, Hashable {
    var red: Double
    var green: Double
    var blue: Double
    static let coral = RGB(red: 0.92, green: 0.32, blue: 0.23)
    static let iris = RGB(red: 0.43, green: 0.37, blue: 0.95)
}

enum ReminderAlert: Hashable, Sendable {
    case relative(Int)
    case absolute(Date)
    case location
}

enum InvitationStatus: String, Sendable {
    case pending = "Awaiting reply"
    case tentative = "Tentative"
}

struct Entry: Identifiable, Sendable, Hashable {
    var key: String
    var kind: EntryKind
    var title: String
    var start: Date
    var end: Date
    var allDay = false
    var sourceID = ""
    var color = RGB.iris
    var location = ""
    var notes = ""
    var url: URL?
    var meeting: URL?
    var completed = false
    var projected = false
    var recurring = false
    var modified: Date?
    var writable = false
    var cadence: Cadence = .none
    var interval = 1
    var repeatUntil: Date?
    var repeatCount: Int?
    var alerts: [ReminderAlert] = []
    var organizer: String?
    var guests: [String] = []
    var timeZone: TimeZone?
    var invitation: InvitationStatus?
    var isFree = false

    var id: String { "\(kind.rawValue)/\(key)/\(start.timeIntervalSinceReferenceDate)" }

    func joinable(at now: Date, includeEnded: Bool = false) -> Bool {
        meeting != nil && kind == .event && now >= start.addingTimeInterval(-900) && (includeEnded || now < end)
    }

    func matches(_ term: String) -> Bool {
        Self.matches(term, title: title, notes: notes, location: location, url: url)
    }

    static func matches(_ term: String, title: String, notes: String?, location: String?, url: URL?) -> Bool {
        [title, notes, location, url?.absoluteString].contains { $0?.localizedStandardContains(term) == true }
    }

    func isOverdue(at now: Date, calendar: Calendar = .civic()) -> Bool {
        guard kind == .reminder, !completed, !projected else { return false }
        return allDay ? start < calendar.startOfDay(for: now) : start <= now
    }

    func future(_ rule: Calendar.RecurrenceRule, during range: Range<Date>) -> [Entry] {
        guard kind == .reminder, !completed, start < range.upperBound else { return [] }
        // Foundation counts occurrences from the requested lower bound. For a
        // finite series, count from the actual first due date, then clip to view.
        let anchor = rule.end.occurrences == nil ? max(start, range.lowerBound) : start
        return rule.recurrences(of: start, in: anchor..<range.upperBound).compactMap { date in
            guard date > start, range.contains(date) else { return nil }
            var copy = self
            copy.start = date
            copy.end = date
            copy.projected = true
            copy.writable = false
            return copy
        }
    }
}

extension Array where Element == Entry {
    /// Preserve agenda order within each group. A busy calendar gets only one dot.
    var calendarDots: [Entry] {
        var seen = Set<String>()
        var dots: [Entry] = []
        for writable in [true, false] {
            for item in self where (item.writable && !item.kind.isLocal) == writable {
                let key = item.kind.rawValue + "/" + (item.sourceID.isEmpty ? item.key : item.sourceID)
                if seen.insert(key).inserted { dots.append(item) }
                if dots.count == 3 { return dots }
            }
        }
        return dots
    }
}

struct Agenda: Sendable {
    var days: [Date: [Entry]] = [:]
    var overdue: [Entry] = []
    var all: [Entry] = []
    private(set) var nextDeadline: Date?

    mutating func updateDeadlines(at instant: Date, calendar: Calendar) {
        overdue.removeAll(keepingCapacity: true)
        nextDeadline = nil
        for task in all where task.kind == .reminder && !task.completed && !task.projected {
            if task.isOverdue(at: instant, calendar: calendar) { overdue.append(task) }
            else if !task.allDay && nextDeadline == nil { nextDeadline = task.start }
        }
        overdue.reverse()
    }

    init(entries: [Entry] = [], during range: Range<Date> = Date.distantPast..<Date.distantFuture,
         today: Date = .now, calendar: Calendar = .civic()) {
        var seen = Set<String>()
        for entry in entries.sorted(by: { $0.start < $1.start }) where seen.insert(entry.id).inserted {
            guard entry.start < range.upperBound, entry.end > range.lowerBound || entry.start >= range.lowerBound else {
                if entry.isOverdue(at: today, calendar: calendar) { all.append(entry) }
                continue
            }
            all.append(entry)
            var cursor = calendar.startOfDay(for: max(entry.start, range.lowerBound))
            repeat {
                days[cursor, default: []].append(entry)
                let next = calendar.adding(.day, 1, to: cursor)
                guard next > cursor else { break }
                cursor = next
            } while cursor < min(entry.end, range.upperBound)
        }
        updateDeadlines(at: today, calendar: calendar)
        for date in Array(days.keys) {
            days[date]?.sort { a, b in
                if a.allDay != b.allDay { return a.allDay }
                if a.start != b.start { return a.start < b.start }
                return a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
        }
    }

    static func localDates(_ almanac: LunarAlmanac, holidays: Bool, anniversaries: [Anniversary]) -> [Entry] {
        var entries = [Entry]()
        for (date, lunar) in almanac.dates {
            if holidays, let title = lunar.festival {
                entries.append(Entry(key: title, kind: .holiday, title: title, start: date, end: date, allDay: true,
                                     color: .coral, notes: lunar.short))
            }
            for a in anniversaries where a.matches(lunar) {
                entries.append(Entry(key: a.id.uuidString, kind: .anniversary, title: a.title, start: date,
                                     end: date, allDay: true, notes: lunar.short, writable: true))
            }
        }
        return entries
    }
}

enum Meeting {
    private static let domains = ["meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com",
                                  "teams.live.com", "teams.cloud.microsoft", "webex.com", "whereby.com",
                                  "meet.jit.si", "facetime.apple.com", "chime.aws", "gotomeeting.com",
                                  "meet.goto.com", "bluejeans.com", "around.co", "v.ringcentral.com"]

    private static func validHost(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        return url.host?.lowercased()
    }

    private static func isMeeting(_ url: URL) -> Bool {
        guard let host = validHost(url), url.path.count > 1 else { return false }
        return domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func link(in fields: [String]) -> URL? {
        for text in fields {
            for match in text.matches(of: /(?i)https:\/\/[^\s<>"']+/) {
                let candidate = String(match.output).trimmingCharacters(in: CharacterSet(charactersIn: ".,);]}!"))
                guard let url = URL(string: candidate), let host = validHost(url) else { continue }
                if isMeeting(url) { return url }
                // Validate a single destination but keep Microsoft's original protection on click.
                let wrapper = "safelinks.protection.outlook.com"
                guard host == wrapper || host.hasSuffix("." + wrapper),
                      let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                      case let targets = fields.filter({ $0.name.lowercased() == "url" }),
                      targets.count == 1, let text = targets[0].value,
                      let inner = URL(string: text), isMeeting(inner) else { continue }
                return url
            }
        }
        return nil
    }
}

struct Draft: Identifiable, Sendable, Equatable {
    var id = UUID()
    var original: Entry?
    var kind: EntryKind
    var title = ""
    var start: Date
    var end: Date
    var allDay = false
    var sourceID = ""
    var location = ""
    var notes = ""
    var url = ""
    var cadence = Cadence.none
    var interval = 1
    var repeatUntil: Date?
    var repeatCount: Int?
    var alertMinutes: Int?
    var secondAlertMinutes: Int?
    var thirdAlertMinutes: Int?
    var replaceRecurrence = false
    var replaceAlerts = false
    var includeFuture = false

    init(kind: EntryKind, day: Date, calendar: Calendar, now: Date = .now, duration: Int = 60) {
        self.kind = kind
        let hour = calendar.isDate(day, inSameDayAs: now) ? min(23, calendar.component(.hour, from: now) + 1) : 9
        start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
        end = calendar.adding(.minute, duration, to: start)
    }

    init(editing item: Entry) {
        original = item
        kind = item.kind
        title = item.title
        start = item.start
        end = item.end
        allDay = item.allDay
        sourceID = item.sourceID
        location = item.location
        notes = item.notes
        url = item.url?.absoluteString ?? ""
        cadence = item.cadence
        interval = item.interval
        repeatUntil = item.repeatUntil
        repeatCount = item.repeatCount
    }

    var chosenAlerts: [Int] {
        [alertMinutes, secondAlertMinutes, thirdAlertMinutes].compactMap { $0 }
    }

    mutating func moveStart(to newStart: Date, in calendar: Calendar) {
        let duration = end.timeIntervalSince(start)
        if allDay {
            let days = max(1, calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                                       to: dates(in: calendar).end).day ?? 1)
            end = calendar.adding(.day, days, to: calendar.startOfDay(for: newStart))
        } else {
            end = newStart.addingTimeInterval(max(60, duration))
        }
        start = newStart
    }

    func dates(in calendar: Calendar) -> (start: Date, end: Date) {
        guard allDay else { return (start, end) }
        let startDay = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        return (startDay, max(calendar.adding(.day, 1, to: startDay), last))
    }

    var valid: Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !sourceID.isEmpty,
              kind == .reminder || allDay || end > start else { return false }
        if original == nil || replaceRecurrence {
            if cadence != .none {
                guard interval > 0, repeatCount == nil || repeatUntil == nil else { return false }
                if let until = repeatUntil, until < Calendar.civic().startOfDay(for: start) { return false }
                if let repeatCount, repeatCount < 2 { return false }
            }
        }
        if original == nil || replaceAlerts {
            guard Set(chosenAlerts).count == chosenAlerts.count else { return false }
        }
        return url.isEmpty || URL(string: url)?.scheme != nil
    }
}
