import SwiftUI

struct FreeTimePage: View {
    @Environment(Planner.self) private var p
    @Environment(\.calendarPalette) private var colors
    @State private var copied: String?

    private var cities: [TimeZone] {
        p.settings.zones.filter { p.finder.zones.contains($0) }.compactMap(TimeZone.init(identifier:))
    }

    var body: some View {
        let slots = p.availableSlots()
        PageHeader(title: "Find free time")
        ScrollView {
            VStack(spacing: 10) {
                filters.padding(11).modifier(Card())
                if !p.snapshot.allowsEvents && !p.loading {
                    explanation("Allow calendar access to check free time.")
                    ActionButton("Allow Calendars", "calendar") { p.authorize(.event) }
                    ActionButton("Privacy settings", "hand.raised") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                    }.buttonStyle(.borderless)
                } else if p.loading {
                    ProgressView().controlSize(.small).padding()
                } else if p.visibleEventCalendars.isEmpty {
                    explanation("Choose at least one calendar in Settings → Agenda.")
                    ActionButton("Settings", "gearshape") { p.navigate(.settings) }
                } else if slots.isEmpty {
                    explanation("No times fit. Try a shorter meeting, a wider time range or fewer cities.")
                } else {
                    HStack {
                        Text(tr("Available times")).fontWeight(.semibold)
                        Spacer()
                        Text(cities.isEmpty ? p.calendar.timeZone.identifier : tr("Local time first"))
                            .foregroundStyle(colors.secondary).font(.caption)
                    }.padding(.horizontal, 4)
                    ForEach(slots, id: \.start) { slot in option(slot) }
                    Text(tr("Includes busy events on visible calendars. Select a time to review a new event."))
                        .font(.caption).foregroundStyle(colors.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                }
            }
        }
        if !slots.isEmpty {
            let text = slots.map(shareText).joined(separator: "\n\n")
            Button {
                copyToClipboard(text)
                copied = text
            } label: {
                Label(tr(copied == text ? "Copied" : "Copy times"),
                      systemImage: copied == text ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }.buttonStyle(.bordered).controlSize(.large)
                .task(id: copied) {
                    guard copied != nil else { return }
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    copied = nil
                }
        }
    }

    private var filters: some View {
        @Bindable var model = p
        let options = Set([15, 30, 45, 60, 90, 120, p.finder.minutes]).sorted()
        return VStack(spacing: 9) {
            HStack {
                DatePicker(tr("Date"), selection: Binding(get: { p.selection }, set: { p.select($0) }),
                           displayedComponents: .date)
                    .datePickerStyle(.field).labelsHidden()
                Spacer()
                ActionButton("Today", "calendar") { p.select(p.today) }.buttonStyle(.borderless)
                Picker(tr("Search range"), selection: $model.finder.days) {
                    Text(tr("One day")).tag(1)
                    Text(tr("7 days")).tag(7)
                }.labelsHidden().fixedSize()
            }
            HStack {
                Picker(tr("Duration"), selection: $model.finder.minutes) {
                    ForEach(options, id: \.self) { value in Text("\(value) " + tr("min")).tag(value) }
                }
                Spacer()
                Picker(tr("Buffer"), selection: $model.finder.buffer) {
                    ForEach([0, 5, 10, 15, 30], id: \.self) { value in Text("\(value) " + tr("min")).tag(value) }
                }.panelHelp(tr("Leave time before and after busy events"))
            }
            HStack(spacing: 6) {
                Text(tr("Work hours"))
                Spacer()
                hourPicker("Starts", selection: $model.finder.startHour, range: 0..<p.finder.endHour)
                Text("–")
                hourPicker("Ends", selection: $model.finder.endHour, range: (p.finder.startHour + 1)..<25)
            }
            HStack {
                Toggle(tr("Skip weekends"), isOn: $model.finder.weekdaysOnly)
                Spacer()
                Menu {
                    if p.settings.zones.isEmpty {
                        Text(tr("Add cities in Settings → General."))
                        Button(tr("Settings")) { p.navigate(.settings) }
                    }
                    ForEach(p.settings.zones, id: \.self) { id in
                        Toggle(id, isOn: Binding(get: { p.finder.zones.contains(id) }, set: { enabled in
                            if enabled { p.finder.zones.insert(id) }
                            else { p.finder.zones.remove(id) }
                        }))
                    }
                } label: {
                    Label(tr("Time zones") + " · \(cities.count)", systemImage: "globe")
                }.fixedSize().panelHelp(tr("Apply work hours in each selected city"))
            }
            if !cities.isEmpty {
                Text(cities.map { city($0) }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(colors.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.controlSize(.small)
    }

    private func hourPicker(_ label: String, selection: Binding<Int>, range: Range<Int>) -> some View {
        Picker(tr(label), selection: selection) {
            ForEach(range, id: \.self) { hour in Text(String(format: "%02d:00", hour)).tag(hour) }
        }.labelsHidden().fixedSize()
    }

    private func explanation(_ key: String) -> some View {
        Text(tr(key)).multilineTextAlignment(.center).foregroundStyle(colors.secondary).padding()
    }

    private func city(_ zone: TimeZone) -> String {
        (zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier)
            .replacingOccurrences(of: "_", with: " ")
    }

    private func interval(_ slot: DateInterval, in zone: TimeZone) -> String {
        let date = Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: zone)
        let time = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)
        let sameDay = Calendar.civic(in: zone).isDate(slot.start, inSameDayAs: slot.end)
        let endDate = sameDay ? "" : slot.end.formatted(date) + " · "
        return slot.start.formatted(date) + " · " + slot.start.formatted(time) + " – " + endDate + slot.end.formatted(time)
    }

    private func shareText(_ slot: DateInterval) -> String {
        ([p.calendar.timeZone] + cities).map { zone in
            interval(slot, in: zone) + " (\(zone.identifier))"
        }.joined(separator: "\n")
    }

    private func option(_ slot: DateInterval) -> some View {
        Button { p.create(in: slot) } label: {
            HStack(spacing: 10) {
                Image(systemName: "clock").foregroundStyle(colors.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(interval(slot, in: p.calendar.timeZone)).fontWeight(.semibold).monospacedDigit()
                    ForEach(cities, id: \.identifier) { zone in
                        Text(city(zone) + " · " + interval(slot, in: zone))
                            .font(.caption).foregroundStyle(colors.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(colors.accent)
            }.padding(11).contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(Card()).panelHelp(tr("Review new item"))
    }
}
