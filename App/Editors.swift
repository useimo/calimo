import SwiftUI

struct Editor: View {
    @Environment(Planner.self) private var p
    @State var value: Draft
    @FocusState private var focused: Bool
    private var writableSource: Bool {
        p.snapshot.sources.contains { source in
            source.id == value.sourceID && source.kind == value.kind && source.writable &&
                (p.settings.selected?.contains(source.id) ?? true)
        }
    }

    var body: some View {
        PageHeader(title: value.original == nil ? "New item" : "Edit")
        if value.original == nil {
            PillTabs(selection: $value.kind, options: [
                .init(.event, "Event", "calendar", help: "New event"),
                .init(.reminder, "Reminder", "checklist", help: "New reminder")
            ]).onChange(of: value.kind) { p.chooseSource(for: &value) }
        }
        Form {
            Section {
                TextField(tr("Title"), text: $value.title).focused($focused)
                let allowed = value.kind == .event ? p.snapshot.allowsEvents : p.snapshot.allowsReminders
                if allowed {
                    let sources = p.writableSources(for: value.kind)
                    Picker(tr(value.kind == .event ? "Calendar" : "List"), selection: $value.sourceID) {
                        if !sources.contains(where: { $0.id == value.sourceID }) {
                            Text(tr("Choose…")).tag(value.sourceID)
                        }
                        ForEach(sources) { Text($0.title).tag($0.id) }
                    }.actionPointer()
                    .onChange(of: sources, initial: true) { if value.sourceID.isEmpty { p.chooseSource(for: &value) } }
                    if sources.isEmpty { Text(tr("Select a writable calendar or list in Settings.")).foregroundStyle(.secondary) }
                } else {
                    ActionButton(value.kind == .event ? "Allow Calendars" : "Allow Reminders",
                                 value.kind == .event ? "calendar" : "checklist") { p.authorize(value.kind) }
                }
                Toggle(tr("All day"), isOn: $value.allDay).actionPointer()
                DatePicker(tr(value.kind == .event ? "Starts" : "Due"), selection: Binding(
                    get: { value.start }, set: { value.moveStart(to: $0, in: p.calendar) }
                ), displayedComponents: value.allDay ? [.date] : [.date,.hourAndMinute])
                if value.kind == .event {
                    if value.allDay {
                        DatePicker(tr("Last day"), selection: Binding(get: {
                            p.calendar.adding(.day, -1, to: value.dates(in: p.calendar).end)
                        }, set: { value.end = p.calendar.adding(.day, 1, to: $0) }),
                                   in: p.calendar.startOfDay(for: value.start)..., displayedComponents: [.date])
                    } else {
                        DatePicker(tr("Ends"), selection: $value.end, in: value.start...)
                    }
                }
            }
            RepeatAndAlerts(value: $value)
            Section {
                TextField(tr("Location"), text: $value.location)
                TextField("URL", text: $value.url)
                TextField(tr("Notes"), text: $value.notes, axis: .vertical).lineLimit(2...7)
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)
        HStack {
            if value.original == nil {
                ActionButton("Lunar anniversary", "moon.stars") { p.navigate(.calendar); p.create(.anniversary) }
                    .buttonStyle(.borderless)
            }
            Spacer()
            ActionButton("Cancel", "xmark", shortcut: "Esc") { p.back() }
            ActionButton("Save", "checkmark", shortcut: "↩") { p.save(value) }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(!value.valid || p.isSaving || p.demo || !writableSource)
        }
        .onAppear { focused = true }
    }
}

struct Detail: View {
    @Environment(Planner.self) private var p
    let item: Entry
    @State private var deleting = false

    var body: some View {
        PageHeader(title: item.kind.rawValue)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(item.title).font(.title2.bold())
                if let source = p.snapshot.sources.first(where: { $0.id == item.sourceID }) {
                    Label(source.title, systemImage: "circle.fill").foregroundStyle(Color(item.color))
                }
                Text(item.start.formatted(date: .complete, time: item.allDay ? .omitted : .shortened))
                if item.kind == .event && (!item.allDay || item.end > p.calendar.adding(.day, 1, to: item.start)) {
                    let last = item.allDay ? p.calendar.adding(.day, -1, to: item.end) : item.end
                    Text(tr("Ends") + "  " + last.formatted(date: .abbreviated, time: item.allDay ? .omitted : .shortened))
                }
                EntryMetadata(item: item)
                if item.projected { Text(tr("Only the current occurrence can be completed.")).foregroundStyle(.secondary) }
                if !item.location.isEmpty { Label(item.location, systemImage: "mappin.and.ellipse") }
                if item.meeting != nil, !p.demo {
                    Button { p.join(item) } label: { Label(tr("Join meeting"), systemImage: "video.fill") }
                        .buttonStyle(.borderedProminent).panelHelp(tr("Join meeting"))
                        .disabled(!item.joinable(at: p.now, includeEnded: p.settings.allowEnded))
                }
                if let url = item.url, ["https","http"].contains(url.scheme?.lowercased() ?? "") {
                    Link(url.absoluteString, destination: url).actionPointer()
                }
                if !item.notes.isEmpty { Text(item.notes) }
            }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16).modifier(Card())
        }
        HStack {
            if item.writable && !item.projected {
                ActionButton("Delete", "trash", role: .destructive) { deleting = true }
                Spacer()
                if item.kind == .reminder {
                    ActionButton(item.completed ? "Mark incomplete" : "Mark complete",
                                 item.completed ? "circle" : "checkmark.circle") { p.toggle(item); p.back() }
                }
                ActionButton("Edit", "pencil") {
                    p.edit(item)
                }.buttonStyle(.borderedProminent)
            } else {
                ActionButton("Show date", "calendar") { p.select(item.start); p.navigate(.calendar) }
            }
        }.disabled(p.isSaving)
        .entryDeletion(item, isPresented: $deleting)
    }
}

private struct RepeatAndAlerts: View {
    @Environment(Planner.self) var p
    @Binding var value: Draft
    private enum Limit: String, CaseIterable {
        case never = "Never", date = "On date", count = "After count"
    }

    private var limit: Binding<Limit> {
        Binding(get: {
            if value.repeatUntil != nil { return .date }
            return value.repeatCount == nil ? .never : .count
        }, set: { choice in
            value.repeatUntil = choice == .date ? p.calendar.adding(.year, 1, to: value.start) : nil
            value.repeatCount = choice == .count ? 10 : nil
        })
    }

    var body: some View {
        Section {
            if value.original?.recurring == true && value.kind == .event {
                Toggle(tr("This and future events"), isOn: $value.includeFuture).actionPointer()
                    .onChange(of: value.includeFuture) { if !value.includeFuture { value.replaceRecurrence = false } }
            }
            if value.original != nil {
                Toggle(tr("Replace repeat rule"), isOn: $value.replaceRecurrence).actionPointer()
                    .disabled(value.kind == .event && value.original?.recurring == true && !value.includeFuture)
                Toggle(tr("Replace alerts"), isOn: $value.replaceAlerts).actionPointer()
            }
            if value.original == nil || value.replaceRecurrence {
                Picker(tr("Repeat"), selection: $value.cadence) {
                    ForEach(Cadence.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
                }.actionPointer()
                if value.cadence != .none {
                    Stepper(tr("Interval") + "  × \(value.interval)", value: $value.interval, in: 1...99).actionPointer()
                    Picker(tr("End repeat"), selection: limit) {
                        ForEach(Limit.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
                    }.actionPointer()
                    if let until = Binding($value.repeatUntil) {
                        DatePicker(tr("Until"), selection: until, in: p.calendar.startOfDay(for: value.start)..., displayedComponents: [.date])
                    }
                    if let count = Binding($value.repeatCount) {
                        Stepper(tr("Occurrences") + "  \(count.wrappedValue)", value: count, in: 2...999).actionPointer()
                    }
                }
            }
            if value.original == nil || value.replaceAlerts {
                alert("Alert", selection: $value.alertMinutes)
                if let first = value.alertMinutes {
                    alert("Second alert", selection: $value.secondAlertMinutes, excluding: [first])
                    if let second = value.secondAlertMinutes {
                        alert("Third alert", selection: $value.thirdAlertMinutes, excluding: [first, second])
                    }
                }
            }
        }
        .onChange(of: value.alertMinutes) {
            if value.alertMinutes == nil || value.alertMinutes == value.secondAlertMinutes {
                value.secondAlertMinutes = nil
            }
            if value.alertMinutes == value.thirdAlertMinutes { value.thirdAlertMinutes = nil }
        }
        .onChange(of: value.secondAlertMinutes) {
            if value.secondAlertMinutes == nil || value.secondAlertMinutes == value.thirdAlertMinutes {
                value.thirdAlertMinutes = nil
            }
        }
    }

    private func alert(_ title: String, selection: Binding<Int?>, excluding used: Set<Int> = []) -> some View {
        Picker(tr(title), selection: selection) {
            Text(tr("None")).tag(Int?.none)
            if !used.contains(0) { Text(tr(value.allDay ? "9 AM" : "At start")).tag(Int?.some(0)) }
            ForEach([5, 10, 15, 30, 60, 1440].filter { !used.contains($0) }, id: \.self) { lead in
                Text("\(lead) " + tr("minutes before")).tag(Optional(lead))
            }
        }.actionPointer()
    }
}

private struct EntryMetadata: View {
    let item: Entry

    var body: some View {
        if item.recurring {
            let base = item.cadence == .none ? tr("Repeating") : tr(item.cadence.rawValue)
            Label(base + (item.interval > 1 ? " × \(item.interval)" : ""), systemImage: "repeat")
            if let count = item.repeatCount { Text(tr("Occurrences") + "  \(count)") }
            if let until = item.repeatUntil { Text(tr("Until") + "  " + until.formatted(date: .abbreviated, time: .omitted)) }
        }
        if let zone = item.timeZone, zone != .current, !item.allDay {
            let local = item.start.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, timeZone: zone))
            Label(zone.identifier + " · " + local, systemImage: "globe")
        }
        ForEach(item.alerts.indices, id: \.self) { index in
            Label(alertDescription(item.alerts[index]), systemImage: "bell")
        }
        if let response = item.invitation {
            Label(tr(response.rawValue), systemImage: "envelope")
        }
        if let organizer = item.organizer { Label(tr("Organizer") + " · " + organizer, systemImage: "person") }
        if !item.guests.isEmpty {
            DisclosureGroup(tr("Guests") + " · \(item.guests.count)") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(item.guests.indices, id: \.self) { Text(item.guests[$0]) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func alertDescription(_ alert: ReminderAlert) -> String {
        switch alert {
        case .absolute(let date): return date.formatted(date: .abbreviated, time: .shortened)
        case .relative(let minutes):
            if minutes == 0 { return tr("At start") }
            return item.start.addingTimeInterval(TimeInterval(minutes) * 60).formatted(date: .abbreviated, time: .shortened)
        case .location: return tr("Location")
        }
    }
}
