import SwiftUI
import WidgetKit

extension WidgetDay {
    static func sample() -> WidgetDay {
        let now = Date()
        let calendar = Calendar.civic()
        let entries = [String(localized: "Design review"), String(localized: "Family lunch")].enumerated().map { i, title in
            let start = calendar.date(bySettingHour: i == 0 ? 9 : 12, minute: 30, second: 0, of: now) ?? now
            return Entry(key: String(i), kind: .event, title: title, start: start,
                         end: start.addingTimeInterval(1800), color: i == 0 ? .iris : .coral)
        }
        return WidgetDay(date: now, agenda: Agenda(entries: entries, calendar: calendar), calendar: calendar)
    }
}

private struct DayEntry: TimelineEntry {
    let day: WidgetDay
    let theme: WidgetTheme
    var date: Date { day.date }
}

private struct Days: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(day: .sample(), theme: .system) }

    func snapshot(for configuration: CalimoWidgetIntent, in context: Context) async -> DayEntry {
        if context.isPreview { return DayEntry(day: .sample(), theme: configuration.theme) }
        let days = context.family == .systemSmall ? 1 + WidgetDay.previewDays : 1
        let now = Date()
        let calendar = Calendar.civic()
        let agenda = await EventReader.shared.agenda(from: now, days: days, calendar: calendar)
        return DayEntry(day: WidgetDay(date: now, agenda: agenda, calendar: calendar), theme: configuration.theme)
    }

    func timeline(for configuration: CalimoWidgetIntent, in context: Context) async -> Timeline<DayEntry> {
        // Midnight's preloaded entry needs its own three complete following days.
        let days = context.family == .systemSmall ? 2 + WidgetDay.previewDays : 2
        let now = Date()
        let calendar = Calendar.civic()
        let agenda = await EventReader.shared.agenda(from: now, days: days, calendar: calendar)
        let entries = WidgetDay.timeline(from: now, agenda: agenda, calendar: calendar)
            .map { DayEntry(day: $0, theme: configuration.theme) }
        let tomorrow = calendar.adding(.day, 1, to: calendar.startOfDay(for: now))
        let refresh = agenda == nil ? tomorrow : min(tomorrow, now.addingTimeInterval(3600))
        return Timeline(entries: entries, policy: .after(refresh))
    }
}

private struct WidgetBody: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var margins
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        WidgetCard(day: entry.day, family: family, showsArtwork: mode == .fullColor && showsBackground)
            .padding(family == .accessoryRectangular ? margins : EdgeInsets())
            .modifier(CalendarWidgetStyle(theme: entry.theme))
            .widgetURL(Calendar.civic().dateLink(for: entry.date, scheme: URLScheme.current))
    }
}

@main struct CalimoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Calimo.Today", intent: CalimoWidgetIntent.self, provider: Days()) { entry in
            WidgetBody(entry: entry)
        }
        // The sky spans the Home Screen widget. Keep the system insets on the Lock Screen.
        .contentMarginsDisabled()
        .configurationDisplayName("Calimo")
        .description("Today, the Vietnamese lunar calendar and your events.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}
