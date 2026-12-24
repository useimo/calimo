import Foundation

enum CalendarTheme: String, CaseIterable, Identifiable, Sendable, Codable {
    case light = "Light"
    case blackGlass = "Black Glass"
    case smokeGray = "Smoke Gray"
    case midnight = "Midnight"
    case indigo = "Indigo"

    var id: String { rawValue }
    var isDark: Bool { self != .light }
    static let darkChoices = allCases.filter(\.isDark)
}

// Keep the original raw values for both AppStorage and the Mac's v2 preferences.
enum Appearance: String, CaseIterable, Identifiable, Sendable, Codable {
    case system = "System"
    case light = "Glass"
    case dark = "Dark Glass"

    var id: String { rawValue }
    var forcedDark: Bool? {
        switch self {
        case .system: nil
        case .light: false
        case .dark: true
        }
    }

    func resolved(systemDark: Bool, darkTheme: CalendarTheme = .blackGlass) -> CalendarTheme {
        guard forcedDark ?? systemDark else { return .light }
        return darkTheme.isDark ? darkTheme : .blackGlass
    }

    static let defaultTransparency = 0.6

    static func transparency(_ preference: Double?, reduceTransparency: Bool, increasedContrast: Bool) -> Double {
        if reduceTransparency || increasedContrast { return 0 }
        return min(1, max(0, preference ?? defaultTransparency))
    }
}

extension Calendar {
    static func civic(in zone: TimeZone = .current, startOfWeek: Int = 0) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = .autoupdatingCurrent
        value.timeZone = zone
        value.firstWeekday = (1...7).contains(startOfWeek) ? startOfWeek : Calendar.current.firstWeekday
        return value
    }

    func adding(_ component: Component, _ offset: Int, to date: Date) -> Date {
        self.date(byAdding: component, value: offset, to: date) ?? date
    }

    func weekStart(_ date: Date) -> Date {
        let shift = (component(.weekday, from: date) - firstWeekday + 7) % 7
        return startOfDay(for: adding(.day, -shift, to: date))
    }

    func days(from start: Date, count: Int) -> [Date] {
        (0..<max(0, count)).map { startOfDay(for: adding(.day, $0, to: start)) }
    }

    func weekendColumns(_ days: [Date]) -> IndexSet {
        IndexSet(days.prefix(7).indices.filter { isDateInWeekend(days[$0]) })
    }

    func isoWeek(forRow rowStart: Date) -> Int {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = timeZone
        let thursday = adding(.day, (5 - component(.weekday, from: rowStart) + 7) % 7, to: rowStart)
        return iso.component(.weekOfYear, from: thursday)
    }

    func monthGridStart(_ day: Date) -> Date {
        weekStart(dateInterval(of: .month, for: day)?.start ?? day)
    }

    func monthDays(_ day: Date, weeks: Int = 6) -> [Date] {
        days(from: monthGridStart(day), count: min(10, max(6, weeks)) * 7)
    }

    /// Retain the selected day, clamping a 29th, 30th or 31st to the new month's last day.
    func dayInMonth(year: Int, month: Int, preserving date: Date) -> Date? {
        guard (1...9999).contains(year), (1...12).contains(month),
              let first = self.date(from: DateComponents(year: year, month: month, day: 1)),
              let days = range(of: .day, in: .month, for: first) else { return nil }
        let day = min(component(.day, from: date), days.upperBound - 1)
        return self.date(from: DateComponents(year: year, month: month, day: day))
    }

    func menuDate(on date: Date, showWeekday: Bool = true, showDay: Bool = true,
                  showMonth: Bool = true) -> (text: String, dayRange: NSRange?) {
        var text = ""
        var dayRange: NSRange?
        if showWeekday {
            text = shortWeekdaySymbols[component(.weekday, from: date) - 1]
        }
        if showDay {
            if showWeekday { text += ", " }
            let day = String(component(.day, from: date))
            // Weekdays and months may contain the same digits as the day in Vietnamese.
            dayRange = NSRange(location: text.utf16.count, length: day.utf16.count)
            text += day
        }
        if showMonth {
            if !text.isEmpty { text += " " }
            text += shortMonthSymbols[component(.month, from: date) - 1]
        }
        return (text, dayRange)
    }

    func dateLink(for day: Date, scheme: String = "calimo") -> URL? {
        let c = dateComponents([.year, .month, .day], from: day)
        let stamp = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        return URL(string: "\(scheme)://date/\(stamp)")
    }

    func parseDate(_ text: String) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2],
              let y = Int(parts[0]), (1...9999).contains(y),
              let m = Int(parts[1]), let d = Int(parts[2]),
              let day = date(from: DateComponents(year: y, month: m, day: d)),
              component(.year, from: day) == y, component(.month, from: day) == m,
              component(.day, from: day) == d else { return nil }
        return startOfDay(for: day)
    }

    func resolve(_ link: URL, scheme: String = "calimo", now: Date = Date()) -> Date? {
        guard link.scheme?.lowercased() == scheme, link.host == "date",
              link.pathComponents.count == 2 else { return nil }
        return link.lastPathComponent == "now" ? startOfDay(for: now) : parseDate(link.lastPathComponent)
    }
}

struct LunarDay: Equatable, Sendable {
    let day: Int
    let month: Int
    let leap: Bool

    var short: String { "\(day)/\(month)" + (leap ? "*" : "") }
    var festival: String? {
        guard !leap else { return nil }
        switch (month, day) {
        case (1, 1): return "Tết Nguyên Đán"
        case (1, 2), (1, 3): return "Tết"
        case (1, 15): return "Tết Nguyên Tiêu"
        case (3, 10): return "Giỗ Tổ Hùng Vương"
        case (5, 5): return "Tết Đoan Ngọ"
        case (7, 15): return "Vu Lan"
        case (8, 15): return "Tết Trung Thu"
        case (12, 23): return "Ông Công Ông Táo"
        default: return nil
        }
    }
}

struct LunarCalendar: Sendable {
    private static let zone = TimeZone(secondsFromGMT: 25_200)!
    private let solar = Calendar.civic(in: zone)
    private let lunar: Calendar = {
        var c = Calendar(identifier: .vietnamese)
        c.timeZone = zone
        return c
    }()

    // Match the printed civil date even if the viewer is outside Vietnam.
    func day(on date: Date, in display: Calendar) -> LunarDay {
        var stamp = display.dateComponents([.year, .month, .day], from: date)
        stamp.hour = 12
        let noon = solar.date(from: stamp)!
        var c = lunar.dateComponents([.day, .month, .isLeapMonth], from: noon)
        if c.day == 0 {
            let previous = solar.adding(.day, -1, to: noon)
            c = lunar.dateComponents([.day, .month, .isLeapMonth], from: previous)
            c.day = (c.day ?? 29) + 1
        }
        // Reconcile the intercalary second month around Tết 1985 independently
        // of Foundation's month numbering. Only the four affected lunations differ.
        if stamp.year == 1984 || stamp.year == 1985 {
            let ordinal = (stamp.year ?? 0) * 10000 + (stamp.month ?? 0) * 100 + (stamp.day ?? 0)
            switch ordinal {
            case 19841222..<19850121: return LunarDay(day: c.day!, month: 12, leap: false)
            case 19850121..<19850220: return LunarDay(day: c.day!, month: 1, leap: false)
            case 19850220..<19850321: return LunarDay(day: c.day!, month: 2, leap: false)
            case 19850321..<19850420: return LunarDay(day: c.day!, month: 2, leap: true)
            default: break
            }
        }
        return LunarDay(day: c.day!, month: c.month!, leap: c.isLeapMonth == true)
    }
}

struct Anniversary: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var day: Int
    var month: Int
    var includeLeap = false
    var alert = false

    func matches(_ lunar: LunarDay) -> Bool {
        lunar.day == day && lunar.month == month && (includeLeap || !lunar.leap)
    }
}

struct LunarAlmanac: Sendable {
    let dates: [Date: LunarDay]

    init(from start: Date, count: Int, calendar: Calendar) {
        let converter = LunarCalendar()
        dates = Dictionary(uniqueKeysWithValues: calendar.days(from: start, count: count).map {
            ($0, converter.day(on: $0, in: calendar))
        })
    }
}

struct WorldClock: Sendable {
    let time: String
    let dayOffset: Int

    init(_ date: Date, zone: TimeZone, home: Calendar, locale: Locale = .autoupdatingCurrent) {
        // Text(date, format:) adopts SwiftUI's environment time zone. Format
        // once here so each label retains its own zone and the user's locale.
        time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: zone))
        var destination = home
        destination.timeZone = zone
        let day = destination.dateComponents([.year, .month, .day], from: date)
        let equivalent = home.date(from: day) ?? date
        dayOffset = home.dateComponents([.day], from: home.startOfDay(for: date), to: equivalent).day ?? 0
    }
}
