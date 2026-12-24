import SwiftUI

extension CalendarPalette {
    func entryColor(_ item: Entry) -> Color {
        item.kind == .holiday ? holiday : Color(item.color)
    }
}

struct AgendaList: View {
    @Environment(Planner.self) var p
    @Environment(\.calendarPalette) private var colors
    @State private var expanded = true
    var body: some View {
        let dates = p.calendar.days(from: p.displayDate, count: p.settings.days)
        let overdue = p.settings.overdue && p.displayDate == p.today ? p.agenda.overdue : []
        // A timed task that became overdue today belongs in only one section.
        let late = Set(overdue.map(\.id))
        let shown = dates.compactMap { day -> Date? in
            let hasItems = p.agenda.days[day]?.contains { !late.contains($0.id) } ?? false
            return p.settings.showEmpty || hasItems ? day : nil
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if !overdue.isEmpty {
                    DisclosureGroup(isExpanded: $expanded) {
                        ForEach(overdue) { item in EntryRow(item: item, includeDate: true) }
                    } label: {
                        Text(tr("Overdue") + " · \(overdue.count)").font(.headline).foregroundStyle(.red)
                    }.padding(.vertical, 3)
                }
                if shown.isEmpty && overdue.isEmpty {
                    VStack(spacing: 9) {
                        Text(p.displayDate, format: .dateTime.weekday(.wide).day().month(.wide)).font(.headline)
                        if p.loading { ProgressView().controlSize(.small) }
                        else { Text(tr("Nothing scheduled")).foregroundStyle(.secondary) }
                        if !p.snapshot.allowsEvents || !p.snapshot.allowsReminders {
                            ActionButton("Choose calendars and lists", "calendar.badge.plus") { p.navigate(.settings) }
                                .buttonStyle(.borderless)
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 20)
                }
                ForEach(shown, id: \.self) { day in
                    HStack {
                        if day == p.today { Text(tr("Today")).bold() }
                        else { Text(day, format: .dateTime.weekday(.wide)).bold() }
                        Spacer()
                        Text(day, format: .dateTime.month(.abbreviated).day()).foregroundStyle(colors.secondary)
                    }
                    .font(.callout).padding(.horizontal, 5).padding(.top, day == shown.first ? 5 : 13)
                    if let items = p.agenda.days[day]?.filter({ !late.contains($0.id) }), !items.isEmpty {
                        ForEach(items) { item in EntryRow(item: item) }
                    } else {
                        Text(tr("Nothing scheduled")).font(.callout).foregroundStyle(.secondary).padding(.leading, 5)
                    }
                }
            }.padding(10)
        }
        .id(p.displayDate)
        .scrollIndicators(.never)
        .modifier(Card(agenda: true))
    }
}

struct EntryRow: View {
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors
    let item: Entry
    var includeDate = false
    @State private var hover = false

    private var time: String {
        let date = includeDate ? item.start.formatted(date: .abbreviated, time: .omitted) + " · " : ""
        if item.kind.isLocal { return date + item.notes }
        if item.allDay { return date + tr("All day") }
        let start = item.start.formatted(date: .omitted, time: .shortened)
        if item.kind == .reminder { return date + start }
        let format: Date.FormatStyle.DateStyle = p.calendar.isDate(item.start, inSameDayAs: item.end) ? .omitted : .abbreviated
        return date + start + " – " + item.end.formatted(date: format, time: .shortened)
    }

    var body: some View {
        let done = item.completed || p.pending?.id == item.id
        let late = !done && item.isOverdue(at: p.now, calendar: p.calendar)
        HStack(spacing: 9) {
            if item.kind == .reminder {
                Button { p.toggle(item) } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(item.color))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr(done ? "Mark incomplete" : "Mark complete"))
                .panelHelp(tr(done ? "Mark incomplete" : "Mark complete"))
                .disabled(!item.writable || item.projected || p.isSaving)
            } else if item.kind.isLocal {
                Image(systemName: item.kind == .holiday ? "sparkles" : "birthday.cake.fill").foregroundStyle(colors.entryColor(item))
            } else {
                Capsule().fill(Color(item.color)).frame(width: 4, height: 28)
            }
            Button { p.inspect(item) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(item.title).fontWeight(.semibold).lineLimit(1).strikethrough(done)
                            .foregroundStyle(late ? Color.red : colors.ink)
                        if let reply = item.invitation {
                            Image(systemName: reply == .pending ? "questionmark.circle" : "clock.badge.questionmark")
                                .foregroundStyle(.secondary).accessibilityLabel(tr(reply.rawValue))
                        }
                        if item.recurring { Image(systemName: "repeat").font(.caption2).foregroundStyle(.secondary) }
                    }
                    Text(time + (p.settings.locations && !item.location.isEmpty ? "  ·  " + item.location : ""))
                        .lineLimit(1).font(.caption)
                        .foregroundStyle(late ? .red : colors.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .panelHelp([item.title, item.location, item.notes].filter { !$0.isEmpty }.joined(separator: "\n"))
            if item.meeting != nil {
                Button { p.join(item) } label: {
                    Image(systemName: "video.fill").frame(width: 24, height: 18)
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                .panelHelp(tr("Join meeting"))
                .accessibilityLabel(tr("Join meeting"))
                .disabled(!item.joinable(at: p.now, includeEnded: p.settings.allowEnded))
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 9).fill(hover ? Color.primary.opacity(0.07) :
                       item.kind.isLocal ? colors.entryColor(item).opacity(0.10) : Color.clear))
        .opacity(item.projected || done ? 0.62 : 1)
        .onHover { hover = $0 }
        .entryActions(item)
    }
}

struct WeekTimeline: View {
    @Environment(Planner.self) var p
    @Environment(\.calendarPalette) private var colors
    let hour: CGFloat = 42
    private let timeGutter: CGFloat = 16
    var body: some View {
        let days = p.grid
        VStack(spacing: 4) {
            let allDayCount = days.map { day in p.agenda.days[day]?.filter(\.allDay).count ?? 0 }.max() ?? 0
            if allDayCount > 0 {
                ScrollView {
                HStack(alignment: .top, spacing: 3) {
                ForEach(days, id: \.self) { day in
                    let items = p.agenda.days[day] ?? []
                    VStack(spacing: 3) {
                        ForEach(items.filter(\.allDay)) { row in
                            Button { p.inspect(row) } label: {
                                Text(row.title).font(.caption).lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity)
                                    .padding(.vertical, 4).background(colors.entryColor(row).opacity(0.17), in: .rect(cornerRadius: 5))
                            }.buttonStyle(.plain).panelHelp(row.title).entryActions(row)
                        }
                    }.frame(maxWidth: .infinity)
                }
                }.padding(.leading, timeGutter)
                }.frame(height: CGFloat(min(3, allDayCount) * 25))
            }
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { tick in
                                HStack(spacing: 4) {
                                    Text(String(format: "%02d", tick)).font(.caption2.monospacedDigit())
                                    Rectangle().frame(height: 0.5).opacity(0.27)
                                }.foregroundStyle(.secondary).frame(height: hour, alignment: .top).id(tick)
                            }
                        }
                        HStack(spacing: 2) {
                            ForEach(days, id: \.self) { day in
                                let rows = TimelineBlock.layout(items: p.agenda.days[day] ?? [], on: day, in: p.calendar)
                                GeometryReader { area in
                                    ForEach(rows) { item in
                                        block(item, width: area.size.width)
                                    }
                                }
                                .frame(height: hour * 24)
                            }
                        }.padding(.leading, timeGutter)
                    }
                }
                .background { WeekdayBands(columns: p.highlightedColumns).padding(.leading, timeGutter) }
                .onAppear { proxy.scrollTo(7, anchor: .top) }
            }
            if let items = p.agenda.days[p.selection], !items.isEmpty {
                Divider()
                ScrollView {
                    LazyVStack(spacing: 6) { ForEach(items) { EntryRow(item: $0) } }
                }.frame(maxHeight: p.settings.largerText ? 92 : 84)
            }
        }.padding(9).modifier(Card(agenda: true))
    }

    private func block(_ position: TimelineBlock, width: CGFloat) -> some View {
        let item = position.item
        let top = CGFloat(position.startMinute) * hour / 60
        let bottom = CGFloat(position.endMinute) * hour / 60
        let lane = position.lane
        let span = width / CGFloat(position.laneCount)
        return Button { p.inspect(item) } label: {
            Text(item.title).font(.caption2.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.85).padding(3)
                .frame(width: span, height: bottom - top, alignment: .topLeading)
                .background(Color(item.color).opacity(0.25), in: .rect(cornerRadius: 5))
        }.buttonStyle(.plain).panelHelp(item.title).entryActions(item).offset(x: CGFloat(lane) * span, y: top)
    }
}
