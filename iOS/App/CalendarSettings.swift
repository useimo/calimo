import SwiftUI

struct CalendarSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.calendar) private var calendar
    @Environment(\.calendarPalette) private var colors
    @Binding var appearance: Appearance
    @Binding var darkTheme: CalendarTheme
    @Binding var transparency: Double
    @Binding var defaultCalendarID: String
    @Binding var firstWeekday: Int
    @Binding var highlightWeekends: Bool
    @Binding var showDots: Bool
    @Binding var duration: Int
    let revision: Int
    @State private var calendars: [Source] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ThemePicker(appearance: $appearance, darkTheme: $darkTheme)
                    TransparencyControl(value: $transparency)
                    Picker("Start week on", selection: $firstWeekday) {
                        Text("System").tag(0)
                        ForEach(1...7, id: \.self) { index in
                            Text(calendar.standaloneWeekdaySymbols[index - 1].capitalized).tag(index)
                        }
                    }
                    Toggle("Highlight weekends", isOn: $highlightWeekends).tint(colors.controlTint)
                    Toggle("Show event dots", isOn: $showDots).tint(colors.controlTint)
                } header: {
                    Text("In the app")
                } footer: {
                    Text("To choose a separate theme for a widget, touch and hold it and tap Edit Widget.")
                }
                .listRowBackground(colors.card)
                Section {
                    if !calendars.isEmpty {
                        Picker("Default calendar", selection: $defaultCalendarID) {
                            Text("System").tag("")
                            if !defaultCalendarID.isEmpty && !calendars.contains(where: { $0.id == defaultCalendarID }) {
                                Text("Unavailable").tag(defaultCalendarID)
                            }
                            ForEach(calendars) { Text($0.title).tag($0.id) }
                        }
                    }
                    Picker("Default duration", selection: $duration) {
                        ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                            Text(Duration.seconds(minutes * 60), format: .units(allowed: [.hours, .minutes],
                                 width: .abbreviated)).tag(minutes)
                        }
                    }
                } header: {
                    Text("New events")
                } footer: {
                    Text("For iCloud sync, enable iCloud Calendar and choose the same iCloud calendar on both devices.")
                }
                .listRowBackground(colors.card)
                Section {
                    NavigationLink { WidgetGuide(revision: revision) } label: {
                        Label("Widgets", systemImage: "square.grid.2x2")
                    }
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Calendar access", systemImage: "hand.raised")
                    }
                }
                .listRowBackground(colors.card)
            }
            .calendarSurface()
            // Recreate native picker cells when the open sheet changes color scheme.
            .id(colors.theme)
            .task(id: revision) {
                let sources = await EventReader.shared.writableCalendars()
                if !Task.isCancelled { calendars = sources }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.foregroundStyle(colors.ink)
                }
            }
        }
    }
}
