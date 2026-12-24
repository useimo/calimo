import AppKit
import SwiftUI

/// Runs without a status item, EventKit authorization, live defaults, or notifications.
@MainActor enum Render {
    static func samples(at directory: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try record(Planner(demo: true), to: directory.appendingPathComponent("system.png"))
            for theme in CalendarTheme.allCases {
                let p = Planner(demo: true)
                p.settings.theme = theme.isDark ? .dark : .light
                if theme.isDark { p.settings.darkTheme = theme }
                let name = theme.rawValue.lowercased().replacingOccurrences(of: " ", with: "-")
                try record(p, to: directory.appendingPathComponent(name + ".png"))
            }
            // The third day of Tết in 2027 falls on a Monday.
            let holiday = Planner(demo: true)
            holiday.now = holiday.calendar.adding(.day, 2, to: holiday.now)
            holiday.select(holiday.today)
            for (appearance, name) in [(Appearance.light, "light"), (.dark, "dark")] {
                holiday.settings.theme = appearance
                try record(holiday, to: directory.appendingPathComponent("holiday-\(name).png"))
            }
            let p = Planner(demo: true)
            p.settings.theme = .dark
            p.select(p.calendar.adding(.day, 2, to: p.today))
            try record(p, to: directory.appendingPathComponent("selection.png"))
            p.select(p.today)
            let weekdays = Planner(demo: true)
            weekdays.settings.theme = .light
            weekdays.settings.firstWeekday = 1
            weekdays.settings.highlightDays = [2, 4, 6]
            weekdays.select(weekdays.calendar.adding(.day, 3, to: weekdays.today))
            try record(weekdays, to: directory.appendingPathComponent("weekdays.png"))
            p.weekMode = true
            try record(p, to: directory.appendingPathComponent("week.png"))
            p.navigate(.settings)
            try record(p, to: directory.appendingPathComponent("settings.png"))
            p.navigate(.about)
            try record(p, to: directory.appendingPathComponent("about.png"))
            p.navigate(.settings)
            p.create(text: "Lunch tomorrow 12:30 for 45m")
            try record(p, to: directory.appendingPathComponent("editor.png"))
            p.create(.reminder)
            p.draft?.title = tr("Call Grandma")
            p.draft?.cadence = .weekly
            p.draft?.repeatCount = 4
            p.draft?.alertMinutes = 15
            p.draft?.secondAlertMinutes = 60
            try record(p, to: directory.appendingPathComponent("repeat.png"))
            p.navigate(.timer)
            try record(p, to: directory.appendingPathComponent("timer.png"))
            p.settings.countdown = Countdown(minutes: 10, focus: false, rest: 5, now: p.now)
            try record(p, to: directory.appendingPathComponent("countdown.png"))
            p.settings.countdown = nil
            p.choosePeriod(month: 3)
            p.navigate(.months)
            try record(p, to: directory.appendingPathComponent("months.png"))
            p.choosePeriod(year: 2029)
            p.navigate(.years)
            try record(p, to: directory.appendingPathComponent("years.png"))
            p.select(p.today)
            p.navigate(.search)
            try record(p, to: directory.appendingPathComponent("search.png"))
            p.settings.zones = ["Asia/Tokyo", "Asia/Singapore"]
            p.findTime(FreeTimeQuery(day: p.today, minutes: 45))
            p.finder.buffer = 10
            p.finder.zones = ["Asia/Tokyo"]
            try record(p, to: directory.appendingPathComponent("finder.png"))
            p.settings.zones = []
            p.weekMode = false
            p.navigate(.calendar)
            p.settings.lunar = false
            p.settings.days = 0
            try record(p, to: directory.appendingPathComponent("compact.png"))
            p.settings.days = 7
            p.settings.lunar = true
            p.settings.weeks = 10
            p.settings.largerText = true
            p.settings.isoWeeks = true
            p.settings.zones = ["Asia/Ho_Chi_Minh", "America/Los_Angeles", "Asia/Tokyo"]
            var sample = Entry(key: "long", kind: .event, title: String(repeating: tr("Design review") + " · ", count: 9),
                               start: p.now, end: p.now.addingTimeInterval(3600))
            sample.guests = ["Linh", "Minh"]
            sample.organizer = "Linh"
            sample.alerts = [.relative(-60), .relative(-15)]
            p.agenda = Agenda(entries: [sample], today: p.today, calendar: p.calendar)
            try record(p, maxHeight: 540, to: directory.appendingPathComponent("short.png"))
            p.inspect(sample)
            try record(p, maxHeight: 540, to: directory.appendingPathComponent("details.png"))
        } catch {
            FileHandle.standardError.write(Data("Render failed. \(error)\n".utf8))
            exit(1)
        }
    }

    private static func record(_ model: Planner, maxHeight: CGFloat = 900, to url: URL) throws {
        let layout = PanelLayout(model, available: CGSize(width: 1280, height: maxHeight))
        model.gridHeightLimit = layout.gridLimit
        model.bannerHeight = layout.bannerHeight
        let width = layout.width
        let height = layout.height
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.appearance = model.settings.theme.forcedDark.flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) }
        let host = NSHostingView(rootView: Panel(planner: model).frame(width: width, height: height))
        host.frame = rect
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.13))
        host.displayIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: rect) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: rect, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
    }
}
