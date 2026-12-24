import EventKit
import SwiftUI
import WidgetKit

@main struct CalimoApp: App {
    var body: some Scene {
        WindowGroup { CalendarScreen() }
    }
}

private struct CalendarScreen: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("darkTheme") private var darkTheme = CalendarTheme.blackGlass
    @AppStorage("transparency") private var transparency = Appearance.defaultTransparency
    @AppStorage("defaultCalendarID") private var defaultCalendarID = ""
    @AppStorage("firstWeekday") private var firstWeekday = 0
    @AppStorage("highlightWeekends") private var highlightWeekends = true
    @AppStorage("showDots") private var showDots = true
    @AppStorage("eventDuration") private var duration = 60
    @State private var calendar = Calendar.civic()
    @State private var today = Calendar.civic().startOfDay(for: .now)
    @State private var selected: Date?
    @State private var revision = 0
    @State private var showingSettings = false
    @State private var searching = false
    @State private var session: EventSession?
    @State private var eventError: LocalizedStringKey?
    @State private var agenda: Agenda?
    @State private var loadedGridStart: Date?
    @State private var access = EKEventStore.authorizationStatus(for: .event)

    private var day: Date { selected ?? today }
    private var gridStart: Date { calendar.monthGridStart(day) }
    private var preferredScheme: ColorScheme? {
        appearance.forcedDark.map { $0 ? .dark : .light }
    }
    private var colors: CalendarPalette {
        let high = contrast == .increased
        let level = Appearance.transparency(transparency, reduceTransparency: reduce, increasedContrast: high)
        let theme = appearance.resolved(systemDark: scheme == .dark, darkTheme: darkTheme)
        return CalendarPalette(theme: theme, highContrast: high, transparency: level)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { area in
                let lunar = LunarCalendar().day(on: day, in: calendar)
                let inset = area.safeAreaInsets.top
                let wide = area.size.width > 650
                ScrollView {
                    VStack(spacing: 0) {
                        MoonriseHeader(date: day, lunar: lunar, topInset: wide ? 0 : inset)
                            .frame(height: wide ? 184 : 112 + inset)
                            .clipShape(.rect(cornerRadius: wide ? 22 : 0))
                            .padding(.top, wide ? inset + 14 : 0)
                        VStack(spacing: 14) {
                            month
                            Divider().overlay(colors.line)
                            agendaSection(lunar)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 5)
                        .padding(.bottom, 18)
                    }
                    .frame(maxWidth: 650)
                    .frame(maxWidth: .infinity)
                }
                .refreshable { refresh() }
                .ignoresSafeArea(edges: .top)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .calendarSurface()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $searching) {
                EventSearch(day: day, revision: revision) { presentEvent($0) }
            }
        }
        .sheet(isPresented: $showingSettings) {
            CalendarSettings(appearance: $appearance, darkTheme: $darkTheme, transparency: $transparency,
                             defaultCalendarID: $defaultCalendarID, firstWeekday: $firstWeekday,
                             highlightWeekends: $highlightWeekends, showDots: $showDots,
                             duration: $duration, revision: revision)
                .presentationBackground(.clear)
                .preferredColorScheme(preferredScheme)
        }
        .sheet(item: $session, onDismiss: refresh) { session in
            EventSheet(session: session) { date in
                if let date { select(date) }
                self.session = nil
            }
            .presentationBackground(.clear)
        }
        .alert("Calendar events", isPresented: Binding(get: { eventError != nil }, set: { if !$0 { eventError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if let eventError { Text(eventError) }
        }
        .environment(\.calendarPalette, colors)
        .environment(\.calendar, calendar)
        .preferredColorScheme(preferredScheme)
        .tint(colors.accent)
        .task(id: Load(gridStart: gridStart, revision: revision)) {
            let start = gridStart
            let result = await EventReader.shared.agenda(from: start, days: 6 * 7, calendar: calendar)
            guard !Task.isCancelled else { return }
            agenda = result
            loadedGridStart = start
        }
        .onChange(of: phase, initial: true) { _, new in
            if new == .active { refresh() }
        }
        .onChange(of: firstWeekday) { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
        .onOpenURL { url in
            guard let date = calendar.resolve(url, scheme: URLScheme.current) else { return }
            showingSettings = false
            searching = false
            select(date)
        }
    }

    private struct Load: Equatable {
        let gridStart: Date
        let revision: Int
    }

    private func refresh() {
        let local = Calendar.civic(startOfWeek: firstWeekday)
        if let selected, calendar.timeZone != local.timeZone {
            self.selected = local.date(from: calendar.dateComponents([.year, .month, .day], from: selected))
        }
        calendar = local
        today = local.startOfDay(for: .now)
        access = EKEventStore.authorizationStatus(for: .event)
        if access != .fullAccess {
            agenda = nil
            searching = false
            session = nil
        }
        revision += 1
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func select(_ date: Date) {
        selected = calendar.isDate(date, inSameDayAs: today) ? nil : calendar.startOfDay(for: date)
    }

    private func presentEvent(_ item: Entry? = nil) {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { refresh(); return }
        let store = EKEventStore()
        if let item {
            session = EventSession(store: store, item: item, calendar: calendar)
            if session == nil {
                eventError = "This event has changed or was removed. Please try again."
                refresh()
            }
        } else {
            session = EventSession(store: store, day: day, calendar: calendar, duration: duration,
                                   preferredID: defaultCalendarID)
            if session == nil { eventError = "Add a writable calendar on this device to create events." }
        }
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { selected = nil } label: {
                ViewThatFits(in: .horizontal) {
                    Label("Today", systemImage: "calendar").labelStyle(.titleAndIcon).fixedSize()
                    Label("Today", systemImage: "calendar").labelStyle(.iconOnly)
                }
                .font(.headline).frame(minHeight: 44).contentShape(Rectangle())
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            Button { presentEvent() } label: {
                Label("Add event", systemImage: "plus")
                    .frame(width: 44, height: 44)
                    .foregroundStyle(colors.onAccent)
                    .background(colors.accent, in: Circle())
            }
            .disabled(access != .fullAccess)
            .fixedSize()
            HStack(spacing: 10) {
                Button("Search events", systemImage: "magnifyingglass") { searching = true }
                    .disabled(access != .fullAccess)
                Button("Settings", systemImage: "gearshape.fill") { showingSettings = true }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
        }
        .labelStyle(.iconOnly)
        .font(.title3.weight(.medium))
        .buttonStyle(CalendarActionStyle())
        .foregroundStyle(colors.ink)
        .padding(.horizontal, 19)
        .padding(.vertical, 9)
        .frame(maxWidth: 650)
        .frame(maxWidth: .infinity)
        .background(colors.surface.opacity(0.88))
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider().overlay(colors.line) }
    }

    private var month: some View {
        VStack(spacing: 5) {
            HStack {
                Text(day, format: .dateTime.month(.wide).year())
                    .font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                monthButton("Previous month", symbol: "chevron.left", offset: -1)
                monthButton("Next month", symbol: "chevron.right", offset: 1)
            }
            .font(.headline).padding(.leading, 6)
            DualMonth(selection: day, today: today, calendar: calendar,
                      highlightWeekends: highlightWeekends, agenda: showDots ? agenda : nil, select: select)
        }
        .foregroundStyle(colors.ink)
    }

    private func monthButton(_ title: LocalizedStringKey, symbol: String, offset: Int) -> some View {
        Button { select(calendar.adding(.month, offset, to: day)) } label: {
            Label(title, systemImage: symbol).labelStyle(.iconOnly)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
    }

    private func agendaSection(_ lunar: LunarDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if day == today { Text("Today") }
                else { Text(day, format: .dateTime.month(.wide).day()) }
                Spacer()
                if loadedGridStart == gridStart, let count = agenda?.days[day]?.count, count > 0 {
                    Group {
                        if count == 1 { Text("1 event") }
                        else { Text("\(count) events") }
                    }.font(.subheadline).foregroundStyle(colors.secondary)
                }
            }.font(.title3.bold()).padding(.horizontal, 4)
            if let festival = lunar.festival {
                Label(festival, systemImage: "sparkles").font(.headline)
                    .foregroundStyle(colors.holiday).padding(.horizontal, 5)
            }
            Group {
                if access != .fullAccess {
                    AccessPrompt(status: access, refresh: refresh)
                } else if loadedGridStart != gridStart || agenda == nil {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let events = agenda?.days[day], !events.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(events) { item in
                            if item.id != events.first?.id { Divider() }
                            Button { presentEvent(item) } label: { EventRow(item: item, day: day) }
                                .buttonStyle(.plain)
                        }
                    }
                } else {
                    Label {
                        if day == today { Text("No events today") }
                        else { Text("No events") }
                    } icon: { Image(systemName: "calendar") }
                        .foregroundStyle(colors.secondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { CalendarCard(radius: 22) }
        }
        .foregroundStyle(colors.ink)
    }
}

private struct CalendarActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.55 : 1) : 0.4)
    }
}

private struct AccessPrompt: View {
    @Environment(\.calendarPalette) private var colors
    let status: EKAuthorizationStatus
    let refresh: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var requesting = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Calendar events", systemImage: "calendar.badge.plus").font(.headline)
            if status == .restricted {
                Text("Calendar access is restricted on this device.")
            } else {
                Text("Allow full calendar access to view, search and edit events in Calimo and show them in widgets.")
                    .font(.subheadline).foregroundStyle(colors.secondary)
                if status == .denied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }.foregroundStyle(colors.onAccent)
                } else {
                    Button("Allow calendar access") {
                        requesting = true
                        Task {
                            do {
                                _ = try await EKEventStore().requestFullAccessToEvents()
                                failed = false
                            } catch { failed = true }
                            requesting = false
                            refresh()
                        }
                    }.foregroundStyle(colors.onAccent).disabled(requesting)
                    if failed { Text("Couldn’t request access. Try again.").font(.caption) }
                }
            }
        }
        .buttonStyle(.borderedProminent)
    }
}

struct EventRow: View {
    @Environment(\.calendarPalette) private var colors
    let item: Entry
    let day: Date
    @Environment(\.calendar) private var calendar

    var body: some View {
        HStack(spacing: 12) {
            Capsule().fill(Color(item.color)).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline)
                Group {
                    if item.allDay {
                        Text("All day")
                    } else if item.start < day || item.end > calendar.adding(.day, 1, to: day) {
                        Text(item.start..<item.end, format: .interval.month(.abbreviated).day().hour().minute())
                    } else {
                        Text(item.start..<item.end, format: .interval.hour().minute())
                    }
                }.font(.subheadline).foregroundStyle(colors.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(colors.secondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
