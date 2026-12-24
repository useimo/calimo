import SwiftUI

struct CalendarHeader: View {
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors

    private let sideWidth: CGFloat = 65

    var body: some View {
        // Equal side columns keep the date centered as the localized controls change width.
        HStack(spacing: 3) {
            Button {
                p.select(p.today)
                if p.choosingDate { p.navigate(.calendar) }
            } label: {
                Text(tr("Today"))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, 8)
                    .frame(height: PanelLayout.headerHeight)
                    .background(colors.control, in: Capsule())
            }
            .buttonStyle(.plain)
            .panelHelp(tr("Today") + (p.choosingDate ? "" : "  (" + tr("Space") + ")"))
            .frame(width: sideWidth, alignment: .leading)

            HStack(spacing: 2) {
                heading(.months, date: .dateTime.month(.wide), label: "Choose month")
                heading(.years, date: .dateTime.year(), label: "Choose year")
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 1) {
                if p.screen == .years {
                    IconButton("Earlier years", "chevron.left") { p.yearPage -= 1 }
                        .disabled(p.firstVisibleYear == 1)
                    IconButton("Later years", "chevron.right") { p.yearPage += 1 }
                        .disabled(p.firstVisibleYear == 9988)
                } else {
                    IconButton(p.showsWeek ? "Previous week" : "Previous month", "chevron.left",
                               shortcut: p.choosingDate ? nil : (p.showsWeek ? "⇧↑" : "←")) { advance(-1) }
                    IconButton(p.showsWeek ? "Next week" : "Next month", "chevron.right",
                               shortcut: p.choosingDate ? nil : (p.showsWeek ? "⇧↓" : "→")) { advance(1) }
                }
            }
            .padding(1)
            .background(colors.control, in: Capsule())
            .frame(width: sideWidth, alignment: .trailing)
        }
        .foregroundStyle(colors.ink)
        .frame(height: PanelLayout.headerHeight)
    }

    private func heading(_ screen: Screen, date: Date.FormatStyle, label: String) -> some View {
        let expanded = p.screen == screen
        return Button {
            p.navigate(expanded ? .calendar : screen)
        } label: {
            HStack(spacing: 4) {
                Text(p.focusedMonth, format: date)
                    .font(.system(size: p.settings.largerText ? 19 : 17, weight: screen == .months ? .bold : .semibold))
                    .tracking(-0.35)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8, weight: .bold)).opacity(0.7)
            }
            .foregroundStyle(expanded ? colors.accent : colors.ink)
            .frame(height: PanelLayout.headerHeight)
            .padding(.horizontal, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .panelHelp(expanded ? tr("Close") + "  (Esc)" : tr(label) + (screen == .months ? "  (⇧⌘T)" : ""))
        .accessibilityLabel(tr(label))
        .accessibilityValue(Text(p.focusedMonth, format: date))
        .accessibilityAddTraits(expanded ? .isSelected : [])
    }

    private func advance(_ step: Int) {
        p.move(p.showsWeek ? .weekOfYear : .month, step)
        if p.choosingDate { p.navigate(.calendar) }
    }
}

struct DateChooser: View {
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors

    @State private var jump: Date?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 6) {
            if p.screen == .months {
                HStack {
                    DatePicker(tr("Date"), selection: Binding(get: { jump ?? p.selection }, set: { jump = $0 }),
                               displayedComponents: .date).datePickerStyle(.field).labelsHidden()
                    Spacer()
                    ActionButton("Go to date", "arrow.right.circle", shortcut: "↩") {
                        p.select(jump ?? p.selection)
                        p.navigate(.calendar)
                    }.keyboardShortcut(.defaultAction)
                }.controlSize(.small).frame(height: 24)
                months
            } else { years }
        }
        .onChange(of: p.selection) { jump = nil }
        .padding(8)
        .frame(height: PanelLayout.chooserHeight(p.screen))
        .foregroundStyle(colors.ink)
        .background(colors.shade, in: shape)
        .overlay(shape.strokeBorder(colors.line).allowsHitTesting(false))
        .padding(.bottom, PanelLayout.chooserBottomInset)
    }

    private var months: some View {
        let calendar = p.calendar
        let names = calendar.standaloneMonthSymbols
        let selected = calendar.component(.month, from: p.focusedMonth)
        let thisYear = calendar.isDate(p.today, equalTo: p.focusedMonth, toGranularity: .year)
        let current = calendar.component(.month, from: p.today)
        return HStack(spacing: 6) {
            ForEach(0..<2) { column in
                VStack(spacing: 3) {
                    ForEach(1...6, id: \.self) { row in
                        let month = column * 6 + row
                        let title = names[month - 1]
                        PeriodButton(title: title, selected: month == selected,
                                     current: thisYear && month == current) {
                            p.choosePeriod(month: month)
                        }
                    }
                }
            }
        }
    }

    private var years: some View {
        let selected = p.calendar.component(.year, from: p.focusedMonth)
        let current = p.calendar.component(.year, from: p.today)
        let first = p.firstVisibleYear
        return VStack(spacing: 3) {
            ForEach(0..<3) { row in
                HStack(spacing: 6) {
                    ForEach(0..<4) { column in
                        let year = first + row * 4 + column
                        PeriodButton(title: String(year), selected: year == selected, current: year == current) {
                            p.choosePeriod(year: year)
                        }
                    }
                }
            }
        }
    }
}

private struct PeriodButton: View {
    @Environment(Planner.self) private var p
    let title: String
    let selected: Bool
    let current: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let year = p.screen == .years
        let label = current ? title + " · " + tr(year ? "Current year" : "Current month") : title
        let size: CGFloat = (year ? 14 : 13) + (p.settings.largerText ? 2 : 0)
        Button(action: action) {
            Text(title)
                .font(.system(size: size, weight: selected || current ? .bold : .semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(CalendarTile(selected: selected, current: current, hovered: hovered))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(label)
        .panelHelp(label)
    }
}
