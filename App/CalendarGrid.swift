import SwiftUI

private let weekNumberWidth: CGFloat = 24

struct CalendarGrid: View {
    @Environment(Planner.self) var p

    var body: some View {
        let grid = p.grid
        let cal = p.calendar
        VStack(spacing: PanelLayout.rowSpacing) {
            WeekdayStrip()
            if let limit = p.gridHeightLimit, !p.showsWeek {
                ScrollViewReader { proxy in
                    ScrollView { rows(grid, calendar: cal) }
                        .frame(height: limit)
                        .onChange(of: p.selection, initial: true) {
                            guard let index = grid.firstIndex(of: p.selection) else { return }
                            proxy.scrollTo(index / 7)
                        }
                }
            } else { rows(grid, calendar: cal) }
        }
        .background {
            WeekdayBands(columns: p.highlightedColumns)
                .padding(.leading, p.settings.isoWeeks && !p.showsWeek ? weekNumberWidth : 0)
        }
        .onHover { if !$0 { p.hovered = nil } }
    }

    private func rows(_ grid: [Date], calendar cal: Calendar) -> some View {
        VStack(spacing: PanelLayout.rowSpacing) {
            ForEach(0..<(grid.count / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    if p.settings.isoWeeks && !p.showsWeek {
                        Text(String(cal.isoWeek(forRow: grid[row * 7])))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: weekNumberWidth)
                    }
                    ForEach(0..<7, id: \.self) { column in
                        let day = grid[row * 7 + column]
                        let number = cal.component(.day, from: day)
                        let inMonth = p.showsWeek || cal.isDate(day, equalTo: p.focusedMonth, toGranularity: .month)
                        DayButton(day: day, number: number, inMonth: inMonth)
                    }
                }.id(row)
            }
        }
    }
}

/// Settings uses the same order, labels and highlights as the calendar.
struct WeekdayStrip: View {
    var editable = false
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors

    var body: some View {
        let calendar = p.calendar
        HStack(spacing: 0) {
            if !editable && p.settings.isoWeeks && !p.showsWeek {
                Text("#").frame(width: weekNumberWidth).foregroundStyle(.secondary)
                    .accessibilityLabel(tr("Week numbers"))
            }
            ForEach(p.orderedWeekdays, id: \.self) { weekday in
                let highlighted = p.settings.highlightDays.contains(weekday)
                let name = calendar.weekdaySymbols[weekday - 1]
                let label = Text(calendar.shortWeekdaySymbols[weekday - 1])
                    .fontWeight(.semibold)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(highlighted ? colors.accent : colors.weekday)
                    .contentShape(Rectangle())
                if editable {
                    Button {
                        if highlighted { p.settings.highlightDays.remove(weekday) }
                        else { p.settings.highlightDays.insert(weekday) }
                    } label: { label }
                    .buttonStyle(.plain)
                    .panelHelp(name)
                    .accessibilityLabel(name)
                    .accessibilityAddTraits(highlighted ? .isSelected : [])
                } else {
                    label.accessibilityLabel(name)
                }
            }
        }
        .font(.system(size: p.settings.largerText ? 12.5 : 11.5))
        .frame(height: editable ? 27 : PanelLayout.weekdayHeight)
        .background { if editable { WeekdayBands(columns: p.highlightedColumns) } }
    }
}

private struct DayButton: View {
    let day: Date
    let number: Int
    let inMonth: Bool
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors
    @State private var hover = false

    var body: some View {
        let selected = day == p.selection
        let today = day == p.today
        let items = p.agenda.days[day] ?? []
        let holiday = p.weekdayHoliday(on: day)
        let muted = !inMonth && !selected && !today && !hover
        let height = PanelLayout.rowHeight(p.settings) - PanelLayout.rowSpacing
        Button {
            p.select(day, refocus: p.showsWeek || p.choosingDate)
            if p.choosingDate { p.navigate(.calendar) }
        } label: {
            digits(selected: selected, today: today, muted: muted)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .modifier(CalendarTile(selected: selected, current: today, hovered: hover,
                                       day: true, muted: muted, weekdayHoliday: holiday != nil))
                .overlay(alignment: .bottom) {
                    if p.settings.showDots { eventDots(items, selected: selected, today: today).opacity(muted ? 0.6 : 1).padding(.bottom, 2) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { p.select(day); p.create() })
        .onHover { inside in
            hover = inside
            if inside && p.settings.previews { p.hovered = day }
            else if p.hovered == day { p.hovered = nil }
        }
        .contextMenu { dateCommands }
        .accessibilityLabel(Text(holiday.map { dayLabel + " · " + $0.title } ?? dayLabel))
        .accessibilityValue(Text(descriptionText))
        .panelHelp(([dayLabel] + items.prefix(4).map(\.title)).joined(separator: "\n"), delay: .milliseconds(800))
    }

    private var dayLabel: String {
        (day == p.today ? tr("Today") + " · " : "") + day.formatted(date: .complete, time: .omitted)
    }

    private var descriptionText: String {
        let lunar = p.settings.lunar ? (p.almanac.dates[day]?.short ?? "") : ""
        let count = p.agenda.days[day]?.count ?? 0
        return "\(lunar)  \(count) " + tr("items")
    }

    @ViewBuilder private var dateCommands: some View {
        ActionButton("New event", "calendar.badge.plus") { p.select(day); p.create() }
        ActionButton("New reminder", "checklist") { p.select(day); p.create(.reminder) }
        ActionButton("Lunar anniversary", "moon.stars") { p.select(day); p.create(.anniversary) }
        ActionButton("Open Calendar", "arrow.up.forward.app") { p.openDate?(day) }
    }

    private func digits(selected: Bool, today: Bool, muted: Bool) -> some View {
        let larger = p.settings.largerText
        let weight: Font.Weight = selected ? .bold : (muted ? .regular : .semibold)
        return ZStack {
            Text(String(number))
                .font(.system(size: larger ? 17 : 14.5, weight: weight).monospacedDigit())
                .offset(y: p.settings.lunar ? (larger ? -9 : -8) : -1.5)
            if p.settings.lunar, let lunar = p.almanac.dates[day] {
                let caption = lunar.day == 1 || number == 1 || selected ? lunar.short : String(lunar.day)
                Text(caption)
                    .font(.system(size: larger ? 11 : 9.75, weight: selected || today ? .semibold : .regular).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(.secondary)
                    .opacity(muted ? 0.89 : 1)
                    .offset(y: larger ? 7.5 : 6.5)
            }
        }
    }

    private func eventDots(_ items: [Entry], selected: Bool, today: Bool) -> some View {
        let ink = colors.dayInk(current: today, selected: selected)
        return HStack(spacing: 2) {
            ForEach(items.calendarDots) { item in
                Circle().fill(!selected && p.settings.coloredDots ? colors.entryColor(item) : ink)
                    .frame(width: 3, height: 3)
            }
        }
    }
}
