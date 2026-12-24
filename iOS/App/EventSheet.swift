import SwiftUI

struct EventSheet: View {
    let session: EventSession
    let finish: (Date?) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.calendarPalette) private var colors
    @State private var value: Draft
    @State private var editing: Bool
    @State private var deleting = false
    @State private var discarding = false
    @State private var systemEvent: SystemEvent?
    @State private var failure: String?

    init(session: EventSession, finish: @escaping (Date?) -> Void) {
        self.session = session
        self.finish = finish
        _value = State(initialValue: session.draft)
        _editing = State(initialValue: session.draft.original == nil)
    }

    private var changed: Bool { value != session.draft }
    private var title: LocalizedStringKey {
        if !editing { return "Event details" }
        return value.original == nil ? "New event" : "Edit event"
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing {
                    EventFields(value: $value, session: session)
                    Section {
                        Button("More options", systemImage: "slider.horizontal.3", action: showSystemEditor)
                            .foregroundStyle(colors.accent)
                            .disabled(value.sourceID.isEmpty)
                    }.listRowBackground(colors.card)
                } else if let original = value.original {
                    details(original)
                }
            }
            .calendarSurface()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if editing {
                        Button("Cancel") { if changed { discarding = true } else { cancel() } }
                    } else {
                        Button("Done") { finish(nil) }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if editing {
                        Button("Save") { save() }.disabled(!value.valid || !changed)
                    } else if value.original?.writable == true && !session.usesSystemActions {
                        Button("Edit") { editing = true }
                    }
                }
            }
            .confirmationDialog("Delete event?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete event", role: .destructive) {
                    do {
                        try session.delete(in: calendar)
                        finish(nil)
                    } catch { failure = error.localizedDescription }
                }
            }
            .confirmationDialog("Discard changes?", isPresented: $discarding, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive, action: cancel)
            }
            .alert("Calendar events", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(failure ?? "") }
        }
        .interactiveDismissDisabled(editing && changed)
        .sheet(item: $systemEvent) { event in
            SystemEventSheet(session: event) { close, date in
                systemEvent = nil
                if close { finish(date) }
            }
            .ignoresSafeArea()
            .interactiveDismissDisabled(event.showDetails)
        }
    }

    @ViewBuilder private func details(_ item: Entry) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.title.isEmpty ? String(localized: "Untitled") : item.title).font(.title2.bold())
                if item.allDay {
                    let last = calendar.adding(.day, -1, to: item.end)
                    if last > item.start {
                        Text(item.start..<last, format: .interval.year().month().day())
                    } else {
                        Text(item.start, format: .dateTime.weekday(.wide).month().day().year())
                    }
                    Text("All day").foregroundStyle(colors.secondary)
                } else {
                    Text(item.start..<item.end, format: .interval.year().month(.abbreviated).day().hour().minute())
                }
                LunarLabel(lunar: LunarCalendar().day(on: item.start, in: calendar),
                           isToday: calendar.isDateInToday(item.start)).font(.subheadline.weight(.semibold))
            }
            .padding(.vertical, 5)
            Label { Text(session.calendarName) } icon: { Circle().fill(Color(item.color)).frame(width: 11, height: 11) }
            if item.recurring { Label("Repeating event", systemImage: "repeat") }
            if session.hasAlerts { Label("Alert enabled", systemImage: "bell") }
            if !item.location.isEmpty { Label(item.location, systemImage: "mappin.and.ellipse") }
            if let url = item.url { Link(url.absoluteString, destination: url).foregroundStyle(colors.accent) }
        }
        .listRowBackground(colors.card)
        if !item.notes.isEmpty {
            Section("Notes") { Text(item.notes).textSelection(.enabled) }.listRowBackground(colors.card)
        }
        Section {
            Button("Calendar options", systemImage: "calendar", action: showSystemEditor)
                .foregroundStyle(colors.accent)
            if item.writable && !session.usesSystemActions {
                Button("Delete event", systemImage: "trash", role: .destructive) { deleting = true }
                    .foregroundStyle(.red)
            }
        }.listRowBackground(colors.card)
    }

    private func cancel() {
        if value.original == nil { finish(nil) }
        else { value = session.draft; editing = false }
    }

    private func showSystemEditor() {
        do { systemEvent = try session.systemEvent(editing: editing ? value : nil, in: calendar) }
        catch { failure = error.localizedDescription }
    }

    private func save() {
        do {
            try session.save(value, in: calendar)
            finish(value.dates(in: calendar).start)
        } catch { failure = error.localizedDescription }
    }
}

private struct EventFields: View {
    @Binding var value: Draft
    let session: EventSession
    @Environment(\.calendar) private var calendar
    @Environment(\.calendarPalette) private var colors
    @FocusState private var enteringTitle: Bool

    var body: some View {
        Section {
            TextField("Title", text: $value.title, axis: .vertical)
                .font(.title3.weight(.semibold)).focused($enteringTitle)
            TextField("Location", text: $value.location)
            Picker("Calendar", selection: $value.sourceID) {
                if value.sourceID.isEmpty { Text("Choose a calendar").tag("") }
                ForEach(session.calendars) { source in Text(source.title).tag(source.id) }
            }
        }
        .listRowBackground(colors.card)
        .onAppear { if value.original == nil { enteringTitle = true } }
        Section {
            Toggle("All day", isOn: $value.allDay).tint(colors.controlTint)
            DatePicker("Starts", selection: Binding(
                get: { value.start }, set: { value.moveStart(to: $0, in: calendar) }
            ), displayedComponents: value.allDay ? [.date] : [.date, .hourAndMinute])
            if value.allDay {
                DatePicker("Last day", selection: Binding(
                    get: { calendar.adding(.day, -1, to: value.dates(in: calendar).end) },
                    set: { value.end = calendar.adding(.day, 1, to: $0) }
                ), in: calendar.startOfDay(for: value.start)..., displayedComponents: .date)
            } else {
                DatePicker("Ends", selection: $value.end, in: value.start.addingTimeInterval(60)...)
            }
        }
        .listRowBackground(colors.card)
        Section {
            Picker("Repeat", selection: $value.cadence) {
                ForEach(Cadence.allCases, id: \.self) { cadence in
                    Text(LocalizedStringKey(cadence.rawValue)).tag(cadence)
                }
            }
            Picker("Alert", selection: alert) {
                if session.hasAlerts { Text("Keep existing alerts").tag(AlertChoice.existing) }
                Text("None").tag(AlertChoice.none)
                if value.allDay {
                    Text("9 AM on the day").tag(AlertChoice.before(0))
                    Text("9 AM the day before").tag(AlertChoice.before(1440))
                } else {
                    Text("At start").tag(AlertChoice.before(0))
                    ForEach([5, 10, 15, 30, 60], id: \.self) { minutes in
                        Text("\(minutes) minutes before").tag(AlertChoice.before(minutes))
                    }
                }
            }
            .onChange(of: value.allDay) {
                value.alertMinutes = nil
                value.replaceAlerts = false
            }
        }
        .listRowBackground(colors.card)
        Section {
            TextField("URL", text: $value.url).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("Notes", text: $value.notes, axis: .vertical).lineLimit(3...8)
        }
        .listRowBackground(colors.card)
    }

    private enum AlertChoice: Hashable {
        case existing, none, before(Int)
    }

    private var alert: Binding<AlertChoice> {
        Binding {
            if !value.replaceAlerts && session.hasAlerts { return .existing }
            return value.alertMinutes.map(AlertChoice.before) ?? .none
        } set: { choice in
            value.replaceAlerts = choice != .existing
            if case .before(let minutes) = choice { value.alertMinutes = minutes }
            else { value.alertMinutes = nil }
        }
    }
}
