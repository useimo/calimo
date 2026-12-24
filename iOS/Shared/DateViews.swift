import SwiftUI
import WidgetKit

struct MenuDateLabel: View {
    let date: Date
    var isToday = true
    @Environment(\.calendarPalette) private var colors
    @Environment(\.locale) private var locale

    var body: some View {
        Text(label)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).month(.wide).day()))
    }

    private var label: AttributedString {
        var calendar = Calendar.civic()
        calendar.locale = locale
        let value = calendar.menuDate(on: date)
        var result = AttributedString(value.text)
        if let range = value.dayRange, let day = Range(range, in: result) {
            result[day].inlinePresentationIntent = .stronglyEmphasized
            result[day].foregroundColor = isToday ? colors.currentHeading : colors.accent
        }
        return result
    }
}

struct LunarLabel: View {
    let lunar: LunarDay
    var isToday = true
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "moon.stars.fill")
                .foregroundStyle(isToday ? colors.currentMark : colors.accent)
            Text("Lunar \(lunar.short)")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .foregroundStyle(isToday ? colors.current : colors.accent)
        .accessibilityElement(children: .combine)
    }
}

struct CurrentWeek: View {
    let today: Date
    @Environment(\.calendarPalette) private var colors
    @Environment(\.widgetRenderingMode) private var rendering
    private let calendar = Calendar.civic()

    var body: some View {
        let days = calendar.days(from: calendar.weekStart(today), count: 7)
        let weekends = calendar.weekendColumns(days)
        HStack(spacing: 0) {
            ForEach(days.indices, id: \.self) { column in
                let day = days[column]
                let current = calendar.isDate(day, inSameDayAs: today)
                let badge = current && rendering == .fullColor
                if let url = calendar.dateLink(for: day, scheme: URLScheme.current) {
                    Link(destination: url) {
                        VStack(spacing: 0) {
                            Text(day, format: .dateTime.weekday(.short))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(badge ? CalendarPalette.onTodayFill : (weekends.contains(column) ? colors.accent : colors.weekday))
                            Text(day, format: .dateTime.day())
                                .font(.system(size: 14, weight: current ? .bold : .medium))
                                .foregroundStyle(badge ? CalendarPalette.onTodayFill : colors.ink)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity)
                        .background {
                            if badge { RoundedRectangle(cornerRadius: 8).fill(colors.todayFill) }
                            else if current { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary) }
                        }
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
                        .accessibilityAddTraits(current ? .isSelected : [])
                    }
                }
            }
        }
        .background { WeekdayBands(columns: weekends) }
    }
}

/// The app's month and its compact counterpart in the large widget.
struct DualMonth: View {
    let selection: Date
    let today: Date
    var calendar = Calendar.civic()
    var highlightWeekends = true
    var agenda: Agenda?
    var select: ((Date) -> Void)?
    @Environment(\.calendarPalette) private var colors

    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.horizontalSizeClass) private var widthClass
    private let converter = LunarCalendar()
    private var compact: Bool { select == nil }

    var body: some View {
        let days = calendar.monthDays(selection)
        let weekends = highlightWeekends ? calendar.weekendColumns(days) : []
        let last = days.lastIndex { calendar.isDate(selection, equalTo: $0, toGranularity: .month) } ?? 41
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(0..<7, id: \.self) { column in
                    Text(days[column], format: .dateTime.weekday(.short))
                        .font(.system(size: compact ? 10 : 12, weight: .semibold))
                        .foregroundStyle(weekends.contains(column) ? colors.accent : colors.weekday)
                        .frame(maxWidth: .infinity).padding(.vertical, compact ? 1 : 5)
                }
            }
            ForEach(0...(last / 7), id: \.self) { week in
                GridRow {
                    ForEach(0..<7, id: \.self) { column in
                        let day = days[week * 7 + column]
                        if let select {
                            Button { select(day) } label: { cell(day) }.buttonStyle(.plain)
                        } else if let url = calendar.dateLink(for: day, scheme: URLScheme.current) {
                            Link(destination: url) { cell(day) }
                        }
                    }
                }
            }
        }
        .background { WeekdayBands(columns: weekends) }
    }

    private func cell(_ day: Date) -> some View {
        let number = calendar.component(.day, from: day)
        let lunar = converter.day(on: day, in: calendar)
        let current = calendar.isDate(day, inSameDayAs: today)
        let selected = calendar.isDate(day, inSameDayAs: selection)
        let outside = !current && !calendar.isDate(day, equalTo: selection, toGranularity: .month)
        let holiday = !outside && lunar.festival != nil && !calendar.isDateInWeekend(day)
        let highlighted = current || selected || holiday
        let fullColor = !compact || rendering == .fullColor
        let ink = colors.dayInk(current: current, selected: selected && fullColor, outside: outside, holiday: holiday)
        let detail = lunar.day == 1 || number == 1 || selected ? lunar.short : String(lunar.day)
        let events = agenda?.days[day] ?? []
        let height: CGFloat = widthClass == .regular ? 58 : 46
        return VStack(spacing: 0) {
            Text(String(number))
                .font(.system(size: compact ? 12 : 17, weight: highlighted ? .bold : .medium))
                .foregroundStyle(ink)
            Text(detail)
                .font(.system(size: compact ? 9 : 11, weight: highlighted ? .semibold : .regular))
                .foregroundStyle(highlighted || outside ? ink : colors.secondary)
            if !compact {
                HStack(spacing: 2) {
                    ForEach(events.calendarDots) { item in
                        Circle().fill(selected ? ink : Color(item.color)).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4).padding(.top, 2)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, minHeight: compact ? 26 : height, maxHeight: compact ? .infinity : height)
        .background {
            let tile = RoundedRectangle(cornerRadius: compact ? 7 : 11, style: .continuous)
            if fullColor {
                tile.fill(colors.dayFill(current: current, selected: selected))
                    .frame(maxWidth: compact ? 34 : height - 3)
                    .padding(.vertical, 1)
            } else if current {
                tile.strokeBorder(.primary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityValue(events.isEmpty ? Text("Lunar \(lunar.short)") : Text("Lunar \(lunar.short), events \(events.count)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
