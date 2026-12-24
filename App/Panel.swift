import SwiftUI

struct Panel: View {
    @Bindable var planner: Planner
    var tips = PanelTips()

    var body: some View {
        Surface(theme: planner.settings.theme, darkTheme: planner.settings.darkTheme,
                transparency: planner.settings.transparency) {
            VStack(spacing: 8) {
                switch planner.screen {
                case .calendar, .months, .years: Home()
                case .settings: SettingsPage()
                case .timer: TimerPage()
                case .search: SearchPage()
                case .freeTime: FreeTimePage()
                case .add:
                    if let draft = planner.draft { Editor(value: draft).id(draft.id) }
                case .detail:
                    if let entry = planner.detail { Detail(item: entry) }
                case .anniversary:
                    if let value = planner.anniversary { AnniversaryEditor(value: value) }
                case .shortcuts: ShortcutGuide()
                case .about: AboutPage()
                }
                if let message = planner.notice {
                    HStack {
                        Text(message).font(.callout)
                        Spacer()
                        IconButton("Dismiss", "xmark") { planner.notice = nil }
                    }.padding(.horizontal, 10).modifier(Card())
                }
                if planner.pending != nil {
                    HStack {
                        Text(tr("Completing reminder…"))
                        Spacer()
                        ActionButton("Undo", "arrow.uturn.backward", shortcut: "⌘Z") { planner.undo() }
                    }.padding(10).modifier(Card())
                }
            }
            .padding(PanelLayout.inset)
        }
        .font(.system(size: planner.settings.largerText ? 15 : 13))
        .environment(planner)
        .panelTooltips(tips)
        .onChange(of: planner.screen) { tips.dismiss() }
        .onChange(of: planner.weekMode) { tips.dismiss() }
        .alert(tr("Calimo"), isPresented: Binding(get: { planner.error != nil }, set: { if !$0 { planner.error = nil } })) {
            Button(tr("OK")) { planner.error = nil }
        } message: { Text(planner.error ?? "") }
    }
}

private struct Home: View {
    @Environment(Planner.self) var p
    @State private var dragStart: Int?

    var body: some View {
        VStack(spacing: PanelLayout.spacing) {
            if p.bannerHeight > 0 {
                let day = p.displayDate
                let lunar = p.almanac.dates[day] ?? LunarCalendar().day(on: day, in: p.calendar)
                MoonriseHeader(date: day, lunar: lunar, showLunar: p.settings.lunar)
                    .frame(height: p.bannerHeight)
                    .padding(.horizontal, -PanelLayout.inset)
                    .padding(.top, -PanelLayout.inset)
            }
            CalendarHeader()
            if p.choosingDate {
                DateChooser()
                CalendarGrid()
            } else {
                calendarContent
            }
        }
    }

    @ViewBuilder private var calendarContent: some View {
        @Bindable var model = p
        CalendarGrid()
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                if abs(value.translation.width) > abs(value.translation.height) {
                    p.move(p.weekMode ? .weekOfYear : .month, value.translation.width < 0 ? 1 : -1)
                }
            })
        if !p.weekMode {
            Capsule().fill(.secondary.opacity(0.4)).frame(width: 32, height: 4)
                .frame(maxWidth: .infinity).frame(height: PanelLayout.handleHeight).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { event in
                        if dragStart == nil { dragStart = p.settings.weeks }
                        let rows = (dragStart ?? 6) + Int((event.translation.height / PanelLayout.rowHeight(p.settings)).rounded())
                        p.settings.weeks = min(10, max(6, rows))
                    }.onEnded { _ in dragStart = nil })
                .panelHelp(tr("Drag to change the number of weeks"), pointer: dragStart == nil ? .grabIdle : .grabActive)
                .accessibilityLabel(tr("Calendar rows"))
                .accessibilityValue(String(p.settings.weeks))
                .accessibilityAdjustableAction { direction in
                    p.settings.weeks = min(10, max(6, p.settings.weeks + (direction == .increment ? 1 : -1)))
                }
        }
        if !p.settings.zones.isEmpty { ZoneStrip() }
        if p.showOffset {
            let offset = p.calendar.dateComponents([.day], from: p.today, to: p.displayDate).day ?? 0
            let index = p.calendar.ordinality(of: .day, in: .year, for: p.displayDate) ?? 1
            Text("\(offset) " + tr("days from today") + "  ·  " + tr("Day") + " \(index)").font(.caption)
        }
        if p.weekMode { WeekTimeline() }
        else if p.settings.days > 0 { AgendaList() }
        HStack(spacing: 4) {
            PillTabs(selection: $model.weekMode, options: [
                .init(false, "Month", "calendar", help: "Month view"),
                .init(true, "Week", "calendar.day.timeline.left", help: "Week view")
            ])
            Spacer(minLength: 0)
            ToolStrip {
                IconButton("New event", "plus", shortcut: "⌘N") { p.create() }
                IconButton("Search or add", "magnifyingglass", shortcut: "⌘K") { p.navigate(.search) }
                IconButton("Timer", "timer", selected: p.settings.countdown != nil) { p.navigate(.timer) }
                IconButton(p.settings.pinned ? "Unpin" : "Pin", p.settings.pinned ? "pin.fill" : "pin",
                           selected: p.settings.pinned, shortcut: "P") { p.settings.pinned.toggle() }
                IconButton("Open Calendar", "arrow.up.forward.app", shortcut: "⌘O") { p.openDate?(p.selection) }
                IconButton("Settings", "gearshape", shortcut: "⌘,") { p.navigate(.settings) }
            }
        }
    }
}

private struct ZoneStrip: View {
    @Environment(Planner.self) var p
    var body: some View {
        HStack {
            ForEach(p.settings.zones, id: \.self) { id in
                if let zone = TimeZone(identifier: id) {
                    let clock = WorldClock(p.now, zone: zone, home: p.calendar)
                    VStack(spacing: 1) {
                        Text(id.split(separator: "/").last.map(String.init)?.replacingOccurrences(of: "_", with: " ") ?? id)
                            .foregroundStyle(.secondary).font(.caption).lineLimit(1)
                        HStack(spacing: 3) {
                            Text(clock.time).monospacedDigit().font(.callout.bold())
                            if clock.dayOffset != 0 {
                                Text(String(format: "%+d", clock.dayOffset))
                                    .font(.caption2.bold()).foregroundStyle(.tint)
                            }
                        }
                    }.frame(maxWidth: .infinity)
                }
            }
        }.padding(.vertical, 6).modifier(Card())
    }
}
