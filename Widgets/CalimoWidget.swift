import SwiftUI
import WidgetKit

struct DayEntry: TimelineEntry {
    let date: Date
    let theme: WidgetTheme
}

struct Days: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: .now, theme: .system) }
    func snapshot(for configuration: CalimoWidgetIntent, in context: Context) async -> DayEntry {
        DayEntry(date: .now, theme: configuration.theme)
    }
    func timeline(for configuration: CalimoWidgetIntent, in context: Context) async -> Timeline<DayEntry> {
        let days = Calendar.civic().days(from: Date(), count: 8)
        return Timeline(entries: days.map { DayEntry(date: $0, theme: configuration.theme) }, policy: .atEnd)
    }
}

private struct Today: View {
    let date: Date
    @Environment(\.calendarPalette) private var colors
    var body: some View {
        let value = LunarCalendar().day(on: date, in: .civic())
        VStack(alignment: .leading, spacing: 1) {
            Text(date, format: .dateTime.weekday(.wide)).foregroundStyle(.tint).font(.headline)
            Text(date, format: .dateTime.day()).font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(colors.currentHeading)
            Text(date, format: .dateTime.month(.wide).year()).font(.subheadline.weight(.medium))
            Spacer(minLength: 3)
            VStack(alignment: .leading, spacing: 0) {
                Label("Lunar \(value.short)", systemImage: "moon.stars")
                    .font(.caption.weight(.semibold)).foregroundStyle(colors.accent).lineLimit(1)
                if let festival = value.festival {
                    Text(festival).font(.caption2.bold()).foregroundStyle(colors.holiday).lineLimit(1)
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(colors.surface.opacity(0.92), in: .rect(cornerRadius: 7))
        }.frame(maxWidth: .infinity, alignment: .leading).minimumScaleFactor(0.7)
    }
}

private struct MiniMonth: View {
    let date: Date
    @Environment(\.calendarPalette) private var colors
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        let cal = Calendar.civic()
        let grid = cal.monthDays(date)
        let weekends = cal.weekendColumns(grid)
        let last = grid.lastIndex { cal.isDate(date, equalTo: $0, toGranularity: .month) } ?? 41
        Grid(horizontalSpacing: 1, verticalSpacing: 1) {
            GridRow {
                ForEach(grid.prefix(7), id: \.self) { day in
                    Text(day, format: .dateTime.weekday(.narrow)).font(.caption2.bold()).foregroundStyle(colors.weekday)
                }
            }
            ForEach(0...(last / 7), id: \.self) { row in
                GridRow {
                    ForEach(0..<7, id: \.self) { column in
                        let day = grid[row * 7 + column]
                        let selected = cal.isDate(day, inSameDayAs: date)
                        let inMonth = cal.isDate(date, equalTo: day, toGranularity: .month)
                        let badge = selected && mode == .fullColor
                        if let url = cal.dateLink(for: day, scheme: URLScheme.current) {
                            Link(destination: url) {
                                Text(String(cal.component(.day, from: day))).font(.caption2.monospacedDigit())
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .foregroundStyle(badge ? CalendarPalette.onTodayFill : (inMonth ? colors.ink : colors.outside))
                                    .background(badge ? colors.todayFill : .clear, in: .rect(cornerRadius: 6))
                                    .overlay {
                                        if selected && !badge { Circle().strokeBorder(.primary) }
                                    }
                            }
                        }
                    }
                }
            }
        }
        .background { WeekdayBands(columns: weekends) }
    }
}

private struct WidgetBody: View {
    @Environment(\.widgetFamily) var family
    let entry: DayEntry
    var body: some View {
        HStack(spacing: 10) {
            Today(date: entry.date)
            if family == .systemMedium { MiniMonth(date: entry.date).frame(width: 162) }
        }
        .modifier(CalendarWidgetStyle(theme: entry.theme,
                                      lunarDay: family == .systemSmall ? LunarCalendar().day(on: entry.date, in: .civic()).day : nil))
        .widgetURL(Calendar.civic().dateLink(for: entry.date, scheme: URLScheme.current))
    }
}

@main struct CalimoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Calimo.Day", intent: CalimoWidgetIntent.self, provider: Days()) { entry in
            WidgetBody(entry: entry)
        }
            .configurationDisplayName("Calimo")
            .description("Today, the month and Vietnamese lunar dates.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
