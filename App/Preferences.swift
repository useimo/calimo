import Foundation

struct Shortcut: Codable, Equatable {
    var code: UInt32
    var modifiers: UInt
    var label: String
}

/// The original three values are stored as integers in v2 preferences.
enum MenuDateStyle: Int, Codable {
    case none = 0, outline = 1, filled = 2, text = 3
}

struct Preferences: Codable, Equatable {
    var theme: Appearance = .system
    // Optional keys preserve settings saved before these controls were introduced.
    private var preferredDarkTheme: CalendarTheme?
    var darkTheme: CalendarTheme {
        get { preferredDarkTheme ?? .blackGlass }
        set { preferredDarkTheme = newValue.isDark ? newValue : .blackGlass }
    }
    var transparency: Double?
    var defaultCalendarID: String?
    private var preferredDuration: Int?
    var eventDuration: Int {
        get { preferredDuration ?? 60 }
        set { preferredDuration = newValue }
    }
    var pinned = false
    var upperRight = false
    var weeks = 6
    var firstWeekday = 0
    var isoWeeks = false
    var lunar = Locale.current.region?.identifier == "VN"
    var holidays = Locale.current.region?.identifier == "VN"
    var largerText = false
    var highlightDays: Set<Int> = [1, 7]
    var showDots = true
    var coloredDots = true
    var locations = true
    var previews = true
    var days = 7
    var showEmpty = false
    var completed = false
    var overdue = true
    var allowEnded = false
    var selected: Set<String>?
    var zones: [String] = []
    var anniversaries: [Anniversary] = []
    var clock = ""
    var showMonth = true
    var showWeekday = true
    var iconStyle: MenuDateStyle = .text
    var nextMeeting = true
    var chime = false
    var shortcut: Shortcut?
    var focusLength = 25
    var breakLength = 5
    var timerLength = 10
    var countdown: Countdown?

    func menuDate(on date: Date, calendar: Calendar) -> (text: String, dayRange: NSRange?) {
        calendar.menuDate(on: date, showWeekday: showWeekday, showDay: iconStyle != .none, showMonth: showMonth)
    }

    static let field = "Calimo.preferences.v2"
    static func load(from defaults: UserDefaults) -> Preferences {
        if let data = defaults.data(forKey: field), let saved = try? JSONDecoder().decode(Self.self, from: data) {
            return saved
        }
        var settings = Self()
        let flags: [String: WritableKeyPath<Self, Bool>] = [
            "PinCalimo": \.pinned, "ShowWeeks": \.isoWeeks, "ShowLunarDates": \.lunar,
            "ShowMonthInIcon": \.showMonth, "ShowDayOfWeekInIcon": \.showWeekday,
            "ShowLocation": \.locations, "kShowEventDots": \.showDots, "UseColoredDots": \.coloredDots,
            "ShowCompletedReminders": \.completed, "ShowOverdueReminders": \.overdue,
            "ShowDaysWithNoEventsInAgenda": \.showEmpty, "BeepBeepOnTheHour": \.chime,
            "EnableMeetingButtonIndefinitely": \.allowEnded, "ShowEventPopoverOnHover": \.previews,
            "ShowMeetingIndicator": \.nextMeeting
        ]
        for (key, path) in flags where defaults.object(forKey: key) != nil {
            settings[keyPath: path] = defaults.bool(forKey: key)
        }
        if let ids = defaults.stringArray(forKey: "SelectedCalendars") { settings.selected = Set(ids) }
        if let days = defaults.object(forKey: "ShowEventDays") as? Int { settings.days = min(31, max(0, days)) }
        if let weekday = defaults.object(forKey: "WeekStartDOW") as? Int, (0..<7).contains(weekday) {
            settings.firstWeekday = weekday + 1
        }
        settings.clock = defaults.string(forKey: "ClockFormat") ?? ""
        settings.upperRight = defaults.integer(forKey: "WindowPosition") == 1
        settings.theme = [1: Appearance.light, 2: .dark][defaults.integer(forKey: "ThemePreference")] ?? .system
        return settings
    }
}
